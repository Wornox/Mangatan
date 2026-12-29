import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_ocr_menu.dart';
import 'package:mangayomi/modules/widgets/image_actions_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

const _labels = [
  'Current page OCR',
  'Whole chapter OCR',
  'Remove OCR',
  'Setting OCR',
];

void main() {
  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: buildShioriTheme(
          brightness: Brightness.dark,
          colors: FlexColor.schemesList[2].dark,
          tintSurfaces: false,
          blendLevel: 10,
          density: ShioriDensity.phone,
        ),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Scaffold(
                body: Column(
                  children: [
                    ShioriMenuButton(
                      tooltip: 'OCR',
                      items: readerOcrMenuItems(context),
                    ),
                    TextButton(
                      onPressed: () => showShioriSheet<void>(
                        context,
                        builder: (sheet) => ImageActionsSheet(
                          onSetCover: (_) {},
                          onShare: (_) {},
                          onSave: (_) {},
                          footer: Row(
                            children: [
                              ImageSheetActionButton(
                                label: 'Lookup',
                                icon: Symbols.manage_search_rounded,
                                onPressed: () {},
                              ),
                              ImageSheetActionButton(
                                label: 'OCR',
                                icon: Symbols.document_scanner_rounded,
                                menuItems: readerOcrMenuItems(
                                  context,
                                  onSelected: () => Navigator.pop(sheet),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: const Text('Long press'),
                    ),
                  ],
                ),
              ),
            ),
            GoRoute(
              path: '/ocrSettings',
              builder: (_, _) => const Scaffold(body: Text('OCR settings')),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectMenuOnScreen(WidgetTester tester, Size size) {
    for (final label in _labels) {
      final rect = tester.getRect(find.text(label));
      expect((Offset.zero & size).contains(rect.topLeft), isTrue);
      expect((Offset.zero & size).contains(rect.bottomRight), isTrue);
    }
    final tops = [for (final l in _labels) tester.getTopLeft(find.text(l)).dy];
    expect(tops, [...tops]..sort(), reason: 'in the order asked for');
  }

  for (final size in const [Size(360, 740), Size(1915, 1155)]) {
    testWidgets('both buttons open the same menu at $size', (tester) async {
      await pump(tester, size);
      await tester.tap(find.byTooltip('OCR'));
      await tester.pumpAndSettle();
      expectMenuOnScreen(tester, size);
      await tester.tap(find.text('Setting OCR'));
      await tester.pumpAndSettle();
      expect(find.text('OCR settings'), findsOneWidget);
      GoRouter.of(tester.element(find.text('OCR settings'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Long press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OCR'));
      await tester.pumpAndSettle();
      expectMenuOnScreen(tester, size);
      await tester.tap(find.text('Setting OCR'));
      await tester.pumpAndSettle();
      expect(find.text('OCR settings'), findsOneWidget);
      GoRouter.of(tester.element(find.text('OCR settings'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Lookup'), findsNothing, reason: 'the sheet closed');
    });
  }
}
