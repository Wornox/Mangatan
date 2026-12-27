import 'dart:async';
import 'dart:io';

import 'package:http_interceptor/http_interceptor.dart';

/// The site answered that a page is gone: 404 Not Found or 410 Gone.
class PageRemovedException implements Exception {
  const PageRemovedException(this.url, this.statusCode);

  final Uri url;
  final int statusCode;

  @override
  String toString() => 'HTTP $statusCode: $url';
}

/// Notices when the site answers that the page an extension asks for is gone.
///
/// Extensions rarely look at the status. They search the error page for what
/// a chapter has, and fail with something like "Bad state: No element".
class MissingPageScope {
  MissingPageScope(String pageUrl) : _path = _pathOf(Uri.tryParse(pageUrl));

  static final _zoneKey = Object();

  final String? _path;
  PageRemovedException? _removed;

  /// Runs [operation]. When it fails, or [isEmpty] says that it found nothing,
  /// and the site had answered that the page is gone, that is thrown instead.
  Future<T> run<T>(
    Future<T> Function() operation, {
    required bool Function(T result) isEmpty,
  }) async {
    _removed = null;
    final T result;
    try {
      result = await runZoned(operation, zoneValues: {_zoneKey: this});
    } catch (_) {
      if (_removed case final removed?) throw removed;
      rethrow;
    }
    if (_removed case final removed? when isEmpty(result)) throw removed;
    return result;
  }

  void _record(BaseResponse response) {
    final url = response.request?.url;
    // Only the page itself counts, not a cover or a script it asks for.
    if (url == null || _path == null || _pathOf(url) != _path) return;
    final gone =
        response.statusCode == HttpStatus.notFound ||
        response.statusCode == HttpStatus.gone;
    _removed = gone ? PageRemovedException(url, response.statusCode) : null;
  }

  static String? _pathOf(Uri? url) {
    final parts = url?.pathSegments.where((part) => part.isNotEmpty);
    return parts == null || parts.isEmpty ? null : parts.join('/');
  }
}

/// Tells the [MissingPageScope] a request runs in what the site answered.
class MissingPageInterceptor extends InterceptorContract {
  @override
  Future<BaseRequest> interceptRequest({required BaseRequest request}) async =>
      request;

  @override
  Future<BaseResponse> interceptResponse({
    required BaseResponse response,
  }) async {
    final scope = Zone.current[MissingPageScope._zoneKey];
    if (scope is MissingPageScope) scope._record(response);
    return response;
  }
}
