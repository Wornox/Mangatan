import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:http/io_client.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/http/rhttp/src/model/settings.dart';
import 'package:mangayomi/services/download_manager/download_retry.dart';
import 'package:mangayomi/services/download_manager/page_download_failure.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/download.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/ts_info.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:mangayomi/utils/downloaded_page_file.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:path/path.dart' as path;
import 'package:encrypt/encrypt.dart' as encrypt;

final downloadTaskCancellation = <String, bool>{};

/// Shared Isolate pool to optimize performance
/// Instead of creating a new Isolate for each download,
/// we use a limited pool of workers that process tasks in queue.
class DownloadIsolatePool {
  static DownloadIsolatePool? _instance;
  final List<_PoolWorker> _workers = [];
  final Queue<_DownloadTask> _taskQueue = Queue();
  final Set<int> _availableWorkers = {}; // Track available workers by index
  final int poolSize;
  bool _initialized = false;
  Future<void>? _initializing;
  final Map<String, _PoolWorker> _runningTasks = {};

  /// Cancelled tasks. A download is several tasks with other work between
  /// them, and a cancel in between must stop the next one too.
  final Set<String> _cancelled = {};

  bool isCancelled(String taskId) => _cancelled.contains(taskId);

  /// Forgets an earlier cancel, when a download is asked for again.
  void allowTask(String taskId) => _cancelled.remove(taskId);
  void Function(SendPort)? _testWorkerEntryPoint;

  @visibleForTesting
  DownloadIsolatePool.forTesting({
    this.poolSize = 1,
    required void Function(SendPort) workerEntryPoint,
  }) : _testWorkerEntryPoint = workerEntryPoint;

  DownloadIsolatePool._({this.poolSize = 3});

  /// Get the singleton instance of the pool
  static DownloadIsolatePool get instance {
    _instance ??= DownloadIsolatePool._();
    return _instance!;
  }

  /// Exercises the real file/HTTP worker without the optional Rust transport.
  /// Tests run on CI before the native app library is built.
  @visibleForTesting
  static void configureForTesting() {
    _instance?.dispose();
    _instance = DownloadIsolatePool.forTesting(
      workerEntryPoint: _dartHttpWorkerEntryPoint,
    );
  }

  /// Configure the pool size (call before initialize)
  static void configure({int poolSize = 3}) {
    if (_instance != null && _instance!._initialized) {
      if (kDebugMode) {
        print('[DownloadPool] Cannot reconfigure after initialization');
      }
      return;
    }
    _instance = DownloadIsolatePool._(poolSize: poolSize);
  }

  /// Initialize the Isolate pool
  Future<void> initialize() =>
      _initializing ??= _initialize().catchError((Object error) {
        for (final worker in _workers) {
          worker.dispose();
        }
        _workers.clear();
        _availableWorkers.clear();
        _initializing = null;
        throw error;
      });

  Future<void> _initialize() async {
    if (_initialized) return;

    if (kDebugMode) {
      print('[DownloadPool] Initializing with $poolSize workers...');
    }

    for (int i = 0; i < poolSize; i++) {
      final worker = await _PoolWorker.create(
        i,
        entryPoint: _testWorkerEntryPoint,
      );
      _workers.add(worker);
      _availableWorkers.add(i); // All workers start as available
    }

    _initialized = true;
    if (kDebugMode) {
      print('[DownloadPool] Pool initialized with $poolSize workers');
    }
  }

  /// Submit a file download task (manga/anime)
  Future<bool> _prepareSubmission(
    String taskId,
    void Function(Exception) onError,
  ) async {
    downloadTaskCancellation[taskId] = isCancelled(taskId);
    try {
      if (!_initialized) await initialize();
    } catch (_) {
      downloadTaskCancellation.remove(taskId);
      rethrow;
    }
    if (downloadTaskCancellation[taskId] == true) {
      downloadTaskCancellation.remove(taskId);
      onError(Exception('Download cancelled'));
      return false;
    }
    return true;
  }

  Future<void> submitFileDownload({
    required String taskId,
    required List<PageUrl> pageUrls,
    required int concurrentDownloads,
    required ItemType itemType,
    required void Function(DownloadProgress) onProgress,
    required void Function() onComplete,
    required void Function(Exception) onError,
  }) async {
    if (!await _prepareSubmission(taskId, onError)) return;

    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.fileDownload,
      params: FileDownloadParams(
        pageUrls: pageUrls,
        concurrentDownloads: concurrentDownloads,
        itemType: itemType,
      ),
      sendPort: receivePort.sendPort,
    );

    // Listen for progress messages
    _listenToTask(receivePort, taskId, onProgress, onComplete, onError);
    _enqueueTask(task);
  }

  void _listenToTask(
    ReceivePort receivePort,
    String taskId,
    void Function(DownloadProgress) onProgress,
    void Function() onComplete,
    void Function(Exception) onError,
  ) {
    receivePort.listen((message) {
      if (message is DownloadProgress) {
        onProgress(message);
      } else if (message is DownloadComplete || message is Exception) {
        downloadTaskCancellation.remove(taskId);
        receivePort.close();
        if (message is DownloadComplete) onComplete();
        if (message is Exception) onError(message);
      }
    });
  }

  /// Submit an M3U8 segment download task
  Future<void> submitM3u8Download({
    required String taskId,
    required List<TsInfo> segments,
    required String tempDir,
    required Uint8List? key,
    required Uint8List? iv,
    required int? mediaSequence,
    required int concurrentDownloads,
    required Map<String, String>? headers,
    required ItemType itemType,
    required void Function(DownloadProgress) onProgress,
    required void Function() onComplete,
    required void Function(Exception) onError,
  }) async {
    if (!await _prepareSubmission(taskId, onError)) return;

    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.m3u8Download,
      params: M3u8DownloadParams(
        segments: segments,
        tempDir: tempDir,
        key: key,
        iv: iv,
        mediaSequence: mediaSequence,
        concurrentDownloads: concurrentDownloads,
        headers: headers,
        itemType: itemType,
      ),
      sendPort: receivePort.sendPort,
    );

    _listenToTask(receivePort, taskId, onProgress, onComplete, onError);

    _enqueueTask(task);
  }

  /// Cancel a download task
  void cancelTask(String taskId) {
    _cancelled.add(taskId);
    if (downloadTaskCancellation.containsKey(taskId)) {
      downloadTaskCancellation[taskId] = true;
    }
    final queued = _taskQueue.where((task) => task.taskId == taskId).toList();
    _taskQueue.removeWhere((task) => task.taskId == taskId);
    for (final task in queued) {
      task.sendPort.send(Exception('Download cancelled'));
    }
    _runningTasks[taskId]?.cancelCurrentTask();
  }

  /// Add a task to the queue and try to process it
  void _enqueueTask(_DownloadTask task) {
    _taskQueue.add(task);
    _processQueue();
  }

  /// Process the task queue
  void _processQueue() {
    while (_taskQueue.isNotEmpty && _availableWorkers.isNotEmpty) {
      final task = _taskQueue.removeFirst();
      final workerIndex = _availableWorkers.first;
      _availableWorkers.remove(workerIndex);
      final worker = _workers[workerIndex];

      if (kDebugMode) {
        print(
          '[DownloadPool] Worker $workerIndex starting task ${task.taskId}',
        );
      }

      _runningTasks[task.taskId] = worker;
      worker.executeTask(task).then((_) async {
        _runningTasks.remove(task.taskId);
        if (worker.terminated) {
          _workers[workerIndex] = await _PoolWorker.create(
            workerIndex,
            entryPoint: _testWorkerEntryPoint,
          );
        }
        _availableWorkers.add(workerIndex); // Worker is free again
        if (kDebugMode) {
          print(
            '[DownloadPool] Worker $workerIndex finished task ${task.taskId}, available workers: ${_availableWorkers.length}',
          );
        }
        _processQueue(); // Process the next task
      });
    }
  }

  /// Number of pending tasks
  int get pendingTasks => _taskQueue.length;

  /// Number of active workers
  int get activeWorkers => poolSize - _availableWorkers.length;

  /// Close the pool
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    _workers.clear();
    _taskQueue.clear();
    _cancelled.clear();
    _availableWorkers.clear();
    downloadTaskCancellation.clear();
    _initialized = false;
    _initializing = null;
    _runningTasks.clear();
  }
}

/// Supported task types
enum _TaskType { fileDownload, m3u8Download }

/// Download task
class _DownloadTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort sendPort;

  _DownloadTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.sendPort,
  });
}

/// Parameters for file download
class FileDownloadParams {
  final List<PageUrl> pageUrls;
  final int concurrentDownloads;
  final ItemType itemType;

  FileDownloadParams({
    required this.pageUrls,
    required this.concurrentDownloads,
    required this.itemType,
  });
}

/// Parameters for M3U8 download
class M3u8DownloadParams {
  final List<TsInfo> segments;
  final String tempDir;
  final Uint8List? key;
  final Uint8List? iv;
  final int? mediaSequence;
  final int concurrentDownloads;
  final Map<String, String>? headers;
  final ItemType itemType;

  M3u8DownloadParams({
    required this.segments,
    required this.tempDir,
    required this.key,
    required this.iv,
    required this.mediaSequence,
    required this.concurrentDownloads,
    required this.headers,
    required this.itemType,
  });
}

/// Pool worker that executes tasks in a persistent Isolate
class _PoolWorker {
  final int id;
  late Isolate _isolate;
  late SendPort _sendPort;
  late ReceivePort _receivePort;
  final Completer<void> _ready = Completer();
  void Function(Exception)? _cancelCurrent;
  bool terminated = false;

  void cancelCurrentTask() =>
      _cancelCurrent?.call(Exception('Download cancelled'));

  _PoolWorker._(this.id);

  static Future<_PoolWorker> create(
    int id, {
    void Function(SendPort)? entryPoint,
  }) async {
    final worker = _PoolWorker._(id);
    await worker._spawn(entryPoint);
    return worker;
  }

  Future<void> _spawn(void Function(SendPort)? entryPoint) async {
    _receivePort = ReceivePort();

    _isolate = await Isolate.spawn(
      entryPoint ?? _workerEntryPoint,
      _receivePort.sendPort,
      onError: _receivePort.sendPort,
      onExit: _receivePort.sendPort,
    );

    // Wait for the worker to be ready and get its SendPort
    final completer = Completer<SendPort>();
    _receivePort.listen((message) {
      if (message is SendPort) {
        if (!completer.isCompleted) completer.complete(message);
      } else {
        final error = DownloadPoolException(
          'Download worker exited or failed to initialize',
          message,
        );
        if (!completer.isCompleted) {
          completer.completeError(error);
        } else {
          _cancelCurrent?.call(error);
        }
      }
    });

    try {
      _sendPort = await completer.future.timeout(const Duration(seconds: 30));
    } catch (_) {
      _isolate.kill(priority: Isolate.immediate);
      _receivePort.close();
      rethrow;
    }
    _ready.complete();
  }

  /// Execute a task in this worker
  Future<void> executeTask(_DownloadTask task) async {
    await _ready.future;

    final completer = Completer<void>();

    // Create a port to receive messages from this worker
    final taskPort = ReceivePort();
    _cancelCurrent = (error) {
      // Cancellation must stop disk writes and settle the waiting downloader,
      // otherwise its per-source gate remains held forever.
      _cancelCurrent = null;
      terminated = true;
      taskPort.close();
      _closeFiles().whenComplete(() {
        _isolate.kill(priority: Isolate.immediate);
        _receivePort.close();
        task.sendPort.send(error);
        if (!completer.isCompleted) completer.complete();
      });
    };

    taskPort.listen((message) {
      // Forward the message to the original task port
      task.sendPort.send(message);

      if (message is DownloadComplete || message is Exception) {
        _cancelCurrent = null;
        taskPort.close();
        completer.complete();
      }
    });

    // Send the task to the worker
    _sendPort.send(
      _WorkerTask(
        taskId: task.taskId,
        type: task.type,
        params: task.params,
        replyPort: taskPort.sendPort,
      ),
    );

    return completer.future;
  }

  /// Has the worker close the files it is writing. A killed one leaves them
  /// open for a while, and Windows does not delete an open file.
  Future<void> _closeFiles() async {
    final closed = ReceivePort();
    _sendPort.send(_StopRequest(closed.sendPort));
    try {
      await closed.first.timeout(const Duration(seconds: 2));
    } catch (_) {
      // Stuck or gone already.
    } finally {
      closed.close();
    }
  }

  void dispose() {
    _isolate.kill();
    _receivePort.close();
  }
}

/// Task sent to the worker
class _WorkerTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort replyPort;

  _WorkerTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.replyPort,
  });
}

/// Asks a worker to stop writing. It answers once its files are closed.
class _StopRequest {
  final SendPort replyPort;
  _StopRequest(this.replyPort);
}

// The state of one worker: every isolate has its own copy.
SendPort? _stopReply;
int _filesBeingWritten = 0;
final _stopWriting = <void Function()>{};

void _stopWorker(_StopRequest request) {
  _stopReply = request.replyPort;
  for (final stop in _stopWriting.toList()) {
    stop();
  }
  if (_filesBeingWritten == 0) _stopReply!.send(null);
}

/// Runs [body], which writes a file, unless the worker is to stop.
Future<T> _writingFile<T>(Future<T> Function() body) async {
  if (_stopReply != null) throw DownloadPoolException('Download cancelled');
  _filesBeingWritten++;
  try {
    return await body();
  } finally {
    if (--_filesBeingWritten == 0) _stopReply?.send(null);
  }
}

/// [source], which ends with an error when the worker is to stop.
Stream<List<int>> _untilStopped(Stream<List<int>> source) {
  late final StreamController<List<int>> controller;
  StreamSubscription<List<int>>? subscription;
  void stop() {
    if (controller.isClosed) return;
    controller.addError(DownloadPoolException('Download cancelled'));
    controller.close();
    subscription?.cancel().ignore();
  }

  controller = StreamController(
    onListen: () {
      _stopWriting.add(stop);
      subscription = source.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () {
      _stopWriting.remove(stop);
      return subscription?.cancel();
    },
  );
  return controller.stream;
}

/// Isolate worker entry point
void _workerEntryPoint(SendPort mainPort) async {
  // Initialize dependencies in the Isolate
  await RustLib.init();

  final httpClient = MClient.httpClient(
    settings: const ClientSettings(
      throwOnStatusCode: false,
      tlsSettings: TlsSettings(verifyCertificates: false),
    ),
  );

  await _runWorker(
    mainPort,
    httpClient,
    fallbackClient: IOClient(HttpClient()),
  );
}

void _dartHttpWorkerEntryPoint(SendPort mainPort) async {
  await _runWorker(mainPort, Client());
}

Future<void> _runWorker(
  SendPort mainPort,
  Client httpClient, {
  Client? fallbackClient,
}) async {
  // Create the receive port for this worker
  final receivePort = ReceivePort();

  // Send the SendPort to the main isolate
  mainPort.send(receivePort.sendPort);

  if (kDebugMode) {
    print('[Download worker] Ready');
  }

  Future<void> runTask(_WorkerTask message) async {
    try {
      if (message.type == _TaskType.fileDownload) {
        final params = message.params as FileDownloadParams;
        if (params.itemType == ItemType.anime) {
          await _processFileDownload(params, message.replyPort, httpClient);
        } else {
          await processPageDownloads(
            params,
            message.replyPort,
            httpClient,
            fallbackClient: fallbackClient,
          );
        }
      } else if (message.type == _TaskType.m3u8Download) {
        await processM3u8Download(
          message.params as M3u8DownloadParams,
          message.replyPort,
          httpClient,
        );
      }
    } catch (e) {
      message.replyPort.send(DownloadPoolException('Task failed', e));
    }
  }

  // The pool gives a worker one task at a time. A request to stop must be
  // heard while that task runs.
  await for (final message in receivePort) {
    if (message is _WorkerTask) unawaited(runTask(message));
    if (message is _StopRequest) _stopWorker(message);
  }
}

/// Failures in a row after which a chapter's remaining pages are not tried:
/// by then it is the connection or the site, not a page.
const _maxFailuresInARow = 3;

/// Download a chapter's pages.
///
/// A page that fails does not stop the ones after it, so what is left to
/// retry is only what is really missing. The failures are reported together
/// as one [PagesFailedException].
@visibleForTesting
Future<void> processPageDownloads(
  FileDownloadParams params,
  SendPort replyPort,
  Client client, {
  Client? fallbackClient,
}) async {
  final total = params.pageUrls.length;
  final queue = Queue<PageUrl>.from(params.pageUrls);
  final failures = <PageFailure>[];
  var completed = 0;
  var failuresInARow = 0;
  var gaveUp = false;

  Future<void> worker() async {
    while (queue.isNotEmpty && !gaveUp) {
      final pageUrl = queue.removeFirst();
      try {
        await downloadPage(
          pageUrl,
          client,
          fallbackClient: fallbackClient,
          itemType: params.itemType,
        );
        completed++;
        failuresInARow = 0;
        replyPort.send(
          DownloadProgress(pageUrl: pageUrl, completed, total, params.itemType),
        );
      } catch (error) {
        // Only the errors acted on travel as they are: others may hold
        // something that cannot be sent to another isolate.
        failures.add(
          PageFailure.forFile(
            pageUrl.fileName,
            error is PageStatusException || error is RateLimitedException
                ? error
                : '$error',
          ),
        );
        failuresInARow++;
        // A site still asking to slow down after all that waiting is not
        // going to like the next page better.
        if (queue.isNotEmpty &&
            (error is RateLimitedException ||
                failuresInARow >= _maxFailuresInARow)) {
          gaveUp = true;
        }
      }
    }
  }

  await Future.wait(
    List.generate(max(1, params.concurrentDownloads), (_) => worker()),
  );
  replyPort.send(
    failures.isEmpty
        ? DownloadComplete()
        : PagesFailedException(failures, gaveUp: gaveUp),
  );
}

/// Download one page to its file, adding the extension its bytes call for.
///
/// Asks the way the reader does, so that a page that can be read can be
/// saved: it says it wants an image, a refusal is checked with
/// [fallbackClient], and a slow transfer may take its time as long as data
/// keeps coming.
@visibleForTesting
Future<void> downloadPage(
  PageUrl pageUrl,
  Client client, {
  Client? fallbackClient,
  ItemType itemType = ItemType.manga,
}) async {
  const patience = Duration(seconds: 30);
  var attempt = 0;
  final bytes = await _withRetry(
    () async {
      attempt++;
      final request = Request('GET', Uri.parse(pageUrl.url));
      request.headers['Accept'] =
          'image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8';
      request.headers.addAll(pageUrl.headers ?? {});
      final sender = attempt.isEven ? fallbackClient ?? client : client;
      final response = await sender.send(request).timeout(patience);
      if (response.statusCode != 200) {
        await response.stream.listen((_) {}).cancel();
        throw RateLimitedException.fromResponse(
              response.statusCode,
              response.headers['retry-after'],
            ) ??
            PageStatusException(response.statusCode);
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(patience)) {
        builder.add(chunk);
      }
      if (builder.isEmpty) {
        throw DownloadPoolException('the site sent an empty page');
      }
      final bytes = builder.takeBytes();
      if (itemType == ItemType.manga) {
        _validateMangaPage(
          Response.bytes(bytes, 200, headers: response.headers),
        );
      }
      return bytes;
    },
    3,
    // Once both clients have been told so.
    giveUp: (error) =>
        error is PageStatusException && error.isGone && attempt >= 2,
    unwrap: true,
  );
  // fileName has no extension at this point (see download_provider.dart)
  // - the real one is only knowable now that the bytes are in hand.
  final targetFile = File(
    path.setExtension(pageUrl.fileName!, detectImageExtension(bytes)),
  );
  // Resume and CBZ packing trust the final filename. If a pause kills this
  // worker mid-write, only the temporary file may be left behind.
  final partial = File('${pageUrl.fileName!}.part');
  try {
    await _writingFile(() async {
      await partial.writeAsBytes(bytes);
      await partial.rename(targetFile.path);
    });
  } catch (_) {
    if (await partial.exists()) await partial.delete();
    rethrow;
  }
}

/// Process a video file download
Future<void> _processFileDownload(
  FileDownloadParams params,
  SendPort replyPort,
  Client client,
) async {
  final queue = Queue<PageUrl>.from(params.pageUrls);
  final List<Future<void>> activeTasks = [];

  try {
    while (queue.isNotEmpty || activeTasks.isNotEmpty) {
      while (queue.isNotEmpty &&
          activeTasks.length < params.concurrentDownloads) {
        final pageUrl = queue.removeFirst();
        final task = downloadFile(pageUrl, client, params.itemType, replyPort)
            .catchError((error) {
              replyPort.send(
                DownloadPoolException(
                  'Error downloading ${pageUrl.fileName}',
                  error,
                ),
              );
              throw error;
            });

        activeTasks.add(task);
      }

      if (activeTasks.isNotEmpty) {
        await Future.wait(activeTasks.toList(), eagerError: true);
        activeTasks.clear();
      }
    }

    replyPort.send(DownloadComplete());
  } catch (e) {
    replyPort.send(DownloadPoolException('Download failed', e));
  }
}

/// Download an individual file
@visibleForTesting
Future<void> downloadFile(
  PageUrl pageUrl,
  Client client,
  ItemType itemType,
  SendPort replyPort,
) async {
  try {
    if (itemType != ItemType.anime) {
      await downloadPage(pageUrl, client, itemType: itemType);
    } else {
      // Retain bytes between attempts only when the server supplies a validator.
      // If it ignores Range/If-Range, restart instead of appending a full body.
      var offset = 0;
      String? validator;
      await _withRetry(() async {
        var request = Request('GET', Uri.parse(pageUrl.url));
        request.headers.addAll(pageUrl.headers ?? {});
        if (offset > 0 && validator != null) {
          request.headers.removeWhere(
            (key, _) =>
                key.toLowerCase() == 'range' || key.toLowerCase() == 'if-range',
          );
          request.headers['Range'] = 'bytes=$offset-';
          request.headers['If-Range'] = validator!;
        }
        // Connection/response-headers timeout. Without it, a wifi drop after
        // streaming has begun makes the stream idle-timeout fire, retry, and
        // then hang forever on this send with no network — the download stalls
        // with no progress, no retry, and no error. Bail so _withRetry cycles
        // and, once exhausted, the failure propagates to the UI.
        StreamedResponse response = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        // Accept any 2xx — including 206 Partial Content, which the server
        // returns when the source extension sends `Range: bytes=0-` on the
        // streaming request (e.g. AnimeGG). Rejecting 206 here caused 3
        // retries → silent stall.
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.listen((_) {}).cancel();
          final limited = RateLimitedException.fromResponse(
            response.statusCode,
            response.headers['retry-after'],
          );
          if (limited != null) throw limited;
          throw DownloadPoolException(
            'Failed to download file: ${pageUrl.fileName!} '
            '(status ${response.statusCode})',
          );
        }
        final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
            .firstMatch(response.headers['content-range'] ?? '');
        final append =
            offset > 0 && validator != null && response.statusCode == 206;
        if (response.statusCode == 206 &&
            (range == null ||
                int.parse(range.group(1)!) != (append ? offset : 0))) {
          await response.stream.listen((_) {}).cancel();
          offset = 0;
          validator = null;
          throw DownloadPoolException('Invalid video Content-Range');
        }
        if (!append) offset = 0;
        final etag = response.headers['etag'];
        validator = etag != null && !etag.startsWith('W/')
            ? etag
            : response.headers['last-modified'];
        int total = range != null
            ? int.parse(range.group(3)!)
            : (response.contentLength ?? 0);
        int received = offset;
        // Throttle progress. Emitting on every chunk floods the main isolate
        // with synchronous DB writes (setProgress) and freezes the whole UI
        // while a download runs — worst with large single files (anime .mp4).
        // Send at most once per 1% step (known length) or every 250ms
        // (unknown length); the final 100% is delivered by onComplete.
        int lastPercent = -1;
        final progressWatch = Stopwatch()..start();

        final file = File(pageUrl.fileName!);
        await _writingFile(() async {
          final sink = file.openWrite(
            mode: append ? FileMode.append : FileMode.write,
          );
          try {
            // Idle timeout: if no bytes arrive for 30s the connection has
            // stalled, so fail (and retry) instead of hanging the whole
            // download forever with no progress.
            await for (var value in _untilStopped(response.stream).timeout(
              const Duration(seconds: 30),
              onTimeout: (sink) => sink.addError(
                TimeoutException('Download stalled (no data for 30s)'),
              ),
            )) {
              sink.add(value);
              received += value.length;
              final percent = total > 0 ? (received / total * 100).toInt() : -1;
              final shouldSend = percent >= 0
                  ? percent != lastPercent
                  : progressWatch.elapsedMilliseconds >= 250;
              if (shouldSend) {
                lastPercent = percent;
                if (percent < 0) progressWatch.reset();
                try {
                  replyPort.send(
                    DownloadProgress(
                      percent < 0 ? 0 : percent,
                      100,
                      pageUrl: pageUrl,
                      itemType,
                    ),
                  );
                } catch (_) {}
              }
            }
            if (received == 0 || (total > 0 && received != total)) {
              throw DownloadPoolException(
                'Incomplete video: received $received of $total bytes',
              );
            }
          } finally {
            await sink.flush();
            await sink.close();
            offset = validator != null ? await file.length() : 0;
          }
        });
        try {
          await validateDownloadedVideoFile(file);
        } catch (_) {
          if (await file.exists()) await file.delete();
          offset = 0;
          validator = null;
          rethrow;
        }
      }, 3);
    }
  } catch (e) {
    throw DownloadPoolException(
      'Failed to process file: ${pageUrl.fileName!}',
      e,
    );
  }
}

final _pageErrorPrefix = RegExp(
  r'^(?:<!doctype|<html\b|<head\b|<body\b|\{|\[)',
  caseSensitive: false,
);

void _validateMangaPage(Response response) {
  final bytes = response.bodyBytes;
  // Content-Length refers to the encoded body when the client decompresses it.
  final encoding = response.headers[HttpHeaders.contentEncodingHeader];
  final expected = int.tryParse(
    response.headers[HttpHeaders.contentLengthHeader] ?? '',
  );
  if ((encoding == null || encoding == 'identity') &&
      expected != null &&
      bytes.length < expected) {
    throw DownloadPoolException('Incomplete manga page');
  }

  // Some sources serve real images with the wrong Content-Type. Check the
  // body for common error documents while preserving unknown image formats.
  final prefix = utf8
      .decode(
        Uint8List.sublistView(bytes, 0, min(bytes.length, 256)),
        allowMalformed: true,
      )
      .trimLeft();
  if (prefix.isEmpty || _pageErrorPrefix.hasMatch(prefix)) {
    throw DownloadPoolException(
      'Expected a manga page, received an empty or error response',
    );
  }
}

/// Process an M3U8 download
Future<void> processM3u8Download(
  M3u8DownloadParams params,
  SendPort replyPort,
  Client client,
) async {
  int completed = 0;
  final total = params.segments.length;
  final queue = Queue<TsInfo>.from(params.segments);
  Object? failure;
  Future<void> worker() async {
    while (queue.isNotEmpty && failure == null) {
      final segment = queue.removeFirst();
      try {
        await _downloadSegment(segment, params, client);
        completed++;
        replyPort.send(
          DownloadProgress(completed, total, params.itemType, segment: segment),
        );
      } catch (error) {
        failure ??= error;
      }
    }
  }

  // Refill each slot immediately; a slow segment must not hold up a batch.
  // Settle all writers before reporting failure or reusing this worker.
  await Future.wait(
    List.generate(params.concurrentDownloads.clamp(1, 8), (_) => worker()),
  );
  if (failure != null) {
    replyPort.send(DownloadPoolException('M3U8 download failed', failure));
  } else {
    replyPort.send(DownloadComplete());
  }
}

/// Download a TS segment
Future<void> _downloadSegment(
  TsInfo ts,
  M3u8DownloadParams params,
  Client client,
) async {
  final file = File(path.join(params.tempDir, '${ts.name}.ts'));
  final partial = File('${file.path}.part');
  try {
    await _withRetry(() async {
      try {
        final request = Request('GET', Uri.parse(ts.url));
        request.headers.addAll(params.headers ?? {});
        if (!request.headers.keys.any(
          (name) => name.toLowerCase() == HttpHeaders.rangeHeader,
        )) {
          request.headers[HttpHeaders.rangeHeader] = 'bytes=0-';
        }
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200 && response.statusCode != 206) {
          await response.stream.listen((_) {}).cancel();
          final limited = RateLimitedException.fromResponse(
            response.statusCode,
            response.headers['retry-after'],
          );
          if (limited != null) throw limited;
          throw DownloadPoolException(
            'Failed to download segment: ${ts.name} (status ${response.statusCode})',
          );
        }
        await _writingFile(() async {
          final sink = partial.openWrite();
          try {
            await sink.addStream(
              _untilStopped(response.stream)
                  .timeout(const Duration(seconds: 30)),
            );
            await sink.flush();
          } finally {
            await sink.close();
          }
          final length = await partial.length();
          if (length == 0 ||
              (response.contentLength != null &&
                  length != response.contentLength)) {
            throw DownloadPoolException('Incomplete segment: ${ts.name}');
          }
          if (params.key != null) {
            final bytes = await partial.readAsBytes();
            final index = int.parse(ts.name.substringAfter('TS_'));
            final decrypted = _aesDecrypt(
              (params.mediaSequence ?? 0) + index - 1,
              bytes,
              params.key!,
              iv: params.iv,
            );
            await partial.writeAsBytes(decrypted);
          }
          final contentType =
              response.headers[HttpHeaders.contentTypeHeader] ?? '';
          final head = await partial.openRead(0, 16).expand((b) => b).toList();
          if (!isMp4OrAacPart(head) &&
              (isLikelyMpegTs(ts.url, contentType) ||
                  contentType.toLowerCase().startsWith('image/') ||
                  contentType.toLowerCase().contains('text/html'))) {
            final normalized = normalizeMpegTsSegment(
              await partial.readAsBytes(),
            );
            await partial.writeAsBytes(normalized, flush: true);
          }
          // Only complete, decrypted segments may be reused after a retry.
          await partial.rename(file.path);
        });
      } catch (_) {
        if (await partial.exists()) await partial.delete();
        rethrow;
      }
    }, 3);
  } catch (e) {
    throw DownloadPoolException('Failed to process segment: ${ts.name}', e);
  }
}

const _mpegTsPacketSize = 188;
const _minimumMpegTsSyncRun = 4;
const _maxMpegTsPrefix = 8 * 1024;

bool isLikelyMpegTs(String url, String contentType) {
  final urlPath = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return urlPath.endsWith('.ts') || contentType.toLowerCase().contains('mp2t');
}

/// A part of an MP4 stream, or plain AAC as separate audio often is. Servers
/// label these as anything, so the bytes decide.
bool isMp4OrAacPart(List<int> bytes) {
  if (bytes.length < 8) return false;
  final type = String.fromCharCodes(bytes.sublist(4, 8));
  return const {
        'ftyp',
        'styp',
        'moof',
        'sidx',
        'emsg',
        'prft',
      }.contains(type) ||
      String.fromCharCodes(bytes.take(3)) == 'ID3' ||
      (bytes[0] == 0xff && (bytes[1] & 0xf6) == 0xf0);
}

bool hasErrorMediaPrefix(List<int> bytes) {
  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      List.generate(
        signature.length,
        (index) => bytes[index] == signature[index],
      ).every((matches) => matches);
  final textPrefix = String.fromCharCodes(bytes.take(256)).trimLeft();
  return startsWith([0x89, 0x50, 0x4e, 0x47]) ||
      startsWith([0xff, 0xd8, 0xff]) ||
      startsWith([0x47, 0x49, 0x46, 0x38]) ||
      RegExp(r'^(<!doctype|<html)', caseSensitive: false).hasMatch(textPrefix);
}

/// Removes CDN error-image/junk prefixes and returns a stable MPEG-TS grid.
/// Throws for image/HTML/error bodies so they are retried instead of merged.
Uint8List normalizeMpegTsSegment(List<int> bytes) {
  if (bytes.length < _mpegTsPacketSize * _minimumMpegTsSyncRun) {
    throw DownloadPoolException('Transport stream segment is too small');
  }
  final lastCandidate =
      (bytes.length - (_mpegTsPacketSize * _minimumMpegTsSyncRun)).clamp(
        0,
        _maxMpegTsPrefix,
      );
  int start = -1;
  for (var candidate = 0; candidate <= lastCandidate; candidate++) {
    var aligned = true;
    for (var packet = 0; packet < _minimumMpegTsSyncRun; packet++) {
      if (bytes[candidate + packet * _mpegTsPacketSize] != 0x47) {
        aligned = false;
        break;
      }
    }
    if (aligned) {
      start = candidate;
      break;
    }
  }
  if (start < 0) {
    throw DownloadPoolException('Response is not an MPEG-TS segment');
  }
  final completeLength =
      ((bytes.length - start) ~/ _mpegTsPacketSize) * _mpegTsPacketSize;
  if (completeLength < _mpegTsPacketSize * _minimumMpegTsSyncRun) {
    throw DownloadPoolException('Transport stream segment is incomplete');
  }
  if (start == 0 && completeLength == bytes.length && bytes is Uint8List) {
    return bytes;
  }
  return Uint8List.fromList(bytes.sublist(start, start + completeLength));
}

/// Rejects the common false-success responses before an anime download is
/// recorded as complete. Unknown large containers remain supported.
Future<void> validateDownloadedVideoFile(File file) async {
  if (!await file.exists()) {
    throw DownloadPoolException('Downloaded video file is missing');
  }
  if (await file.length() < 64 * 1024) {
    throw DownloadPoolException('Downloaded video file is too small');
  }
  final handle = await file.open();
  late final Uint8List prefix;
  try {
    prefix = await handle.read(8 * 1024);
  } finally {
    await handle.close();
  }
  if (hasErrorMediaPrefix(prefix)) {
    throw DownloadPoolException(
      'Downloaded video contains an image or HTTP error response',
    );
  }
}

/// AES decryption
Uint8List _aesDecrypt(
  int sequence,
  Uint8List encrypted,
  Uint8List key, {
  Uint8List? iv,
}) {
  try {
    if (iv == null) {
      iv = Uint8List(16);
      ByteData.view(iv.buffer).setUint64(8, sequence);
    }
    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(key), mode: encrypt.AESMode.cbc),
    );
    return Uint8List.fromList(
      encrypter.decryptBytes(encrypt.Encrypted(encrypted), iv: encrypt.IV(iv)),
    );
  } catch (e) {
    throw DownloadPoolException('Decryption failed', e);
  }
}

/// Helper for retry
/// Runs [operation] until it succeeds, waiting longer after each failure.
///
/// The attempts used to follow each other at once, so a server answering
/// 429 got all three within a second and the download failed (#1087). A
/// server asking to slow down gets [rateLimitedAttempts] and the wait it
/// asked for.
///
/// [giveUp] ends it early for a failure that another attempt cannot fix.
/// With [unwrap] the last failure is thrown as it is.
Future<T> _withRetry<T>(
  Future<T> Function() operation,
  int maxRetries, {
  bool Function(Object error)? giveUp,
  bool unwrap = false,
}) async {
  int attempts = 0;
  while (true) {
    try {
      attempts++;
      return await operation();
    } catch (e) {
      final limited = e is RateLimitedException ? e : null;
      final allowed = limited != null
          ? max(maxRetries, rateLimitedAttempts)
          : maxRetries;
      if (attempts >= allowed || (giveUp?.call(e) ?? false)) {
        if (unwrap) rethrow;
        throw DownloadPoolException(
          'Operation failed after $attempts attempts',
          e,
        );
      }
      await Future.delayed(
        retryDelay(attempts, retryAfter: limited?.retryAfter),
      );
    }
  }
}

/// Pool exception
class DownloadPoolException implements Exception {
  final String message;
  final dynamic originalError;

  DownloadPoolException(this.message, [this.originalError]);

  @override
  String toString() =>
      'DownloadPoolException: $message${originalError != null ? ' ($originalError)' : ''}';
}
