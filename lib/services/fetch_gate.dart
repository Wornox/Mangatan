import 'dart:async';

import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/models/source.dart';

/// Lets every source of a search fetch at the same time.
///
/// Only requests that could not run together anyway wait here, and only for
/// each other:
///
/// - The extension server runs one call at a time per extension, so the
///   languages of one extension take turns.
/// - Novel plugins run on [novelWorkers] background workers.
///
/// Waiting here rather than there matters because a request's time limit
/// starts once it is sent: the last of thirty languages would otherwise time
/// out without having been asked. One slow or blocked source never holds up
/// the others.
class FetchGate {
  /// The size of the worker pool in `isolate_service.dart`.
  static const novelWorkers = 4;

  final _lanes = <String, _Lane>{};

  /// Runs [fetch] as soon as [source] may be asked. Returns null without
  /// running it if [isCancelled] by then, as for a row a new query replaced.
  Future<T?> run<T>(
    Source source,
    Future<T> Function() fetch, {
    required bool Function() isCancelled,
  }) async {
    final (key, width) = _laneOf(source);
    if (key == null) return isCancelled() ? null : await fetch();

    final lane = _lanes.putIfAbsent(key, () => _Lane(width));
    await lane.enter();
    try {
      return isCancelled() ? null : await fetch();
    } finally {
      lane.leave();
      if (lane.isIdle) _lanes.remove(key);
    }
  }

  static (String?, int) _laneOf(Source source) {
    switch (source.sourceCodeLanguage) {
      case SourceCodeLanguage.lnreader:
        return ('lnreader', novelWorkers);
      case SourceCodeLanguage.mihon:
        // Without either there is nothing to tell the extension by, and
        // unrelated sources must not end up waiting for each other.
        final known =
            (source.sourceCodeUrl ?? '').isNotEmpty ||
            mihonSourceMetadata(source) != null;
        return (known ? 'mihon ${mihonExtensionGroupKey(source)}' : null, 1);
      default:
        return (null, 0);
    }
  }
}

class _Lane {
  _Lane(this._width);

  final int _width;
  int _active = 0;
  final _waiting = <Completer<void>>[];

  bool get isIdle => _active == 0 && _waiting.isEmpty;

  Future<void> enter() async {
    if (_active < _width) {
      _active++;
      return;
    }
    final turn = Completer<void>();
    _waiting.add(turn);
    // [leave] hands its place over, so the count stays as it is.
    await turn.future;
  }

  void leave() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _active--;
    }
  }
}
