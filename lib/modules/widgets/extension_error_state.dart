import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';
import 'package:material_ui/material_ui.dart';

/// Retain the WebView action after the notification goes away. A plugin can
/// use different hosts for its home page, listings and individual chapters.
class ExtensionErrorState extends StatefulWidget {
  const ExtensionErrorState({
    super.key,
    required this.error,
    required this.onRetry,
    this.sourceUrl,
  });

  final Object error;
  final VoidCallback onRetry;
  final String Function()? sourceUrl;

  @override
  State<ExtensionErrorState> createState() => _ExtensionErrorStateState();
}

class _ExtensionErrorStateState extends State<ExtensionErrorState> {
  /// Pages opened without being asked for, once each: whoever closes one
  /// without passing its check is not shown it again on every retry.
  static final _openedHosts = <String>{};

  @override
  void initState() {
    super.initState();
    final error = widget.error;
    if (error is! SourceBlockedException ||
        error.outcome != CloudflareOutcome.needsPerson ||
        !_openedHosts.add(Uri.parse(error.url).host)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        _open(error.url, closeWhenPassed: true);
      }
    });
  }

  Future<void> _open(
    String url, {
    bool closeWhenPassed = false,
    bool alwaysRetry = false,
  }) async {
    final passed = await context.push<Object?>(
      '/mangawebview',
      extra: {'url': url, 'title': '', 'closeWhenPassed': closeWhenPassed},
    );
    if (mounted && (alwaysRetry || passed == true)) widget.onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    final blocked = error is SourceBlockedException ? error : null;
    final verification = switch (error) {
      LNReaderHttpException failure => failure.verificationUrl,
      _ => null,
    };
    return ErrorState(
      detail: error.toString(),
      onRetry: widget.onRetry,
      secondaryLabel: context.l10n.webview,
      secondaryIcon: Icons.public,
      onSecondary:
          blocked == null && verification == null && widget.sourceUrl == null
          ? null
          : () => _open(
              blocked?.url ?? verification?.toString() ?? widget.sourceUrl!(),
              // A page that is refused without a check stays open to read.
              closeWhenPassed:
                  blocked?.outcome == CloudflareOutcome.needsPerson,
              alwaysRetry: blocked != null || verification != null,
            ),
    );
  }
}
