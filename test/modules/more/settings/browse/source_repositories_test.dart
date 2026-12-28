import 'package:bot_toast/bot_toast.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/modules/more/settings/browse/source_repositories.dart';
import 'package:mangayomi/services/recommended_repos.dart';
import 'package:shiori/shiori.dart';

void main() {
  Future<void> openAddDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          extensionsRepoStateProvider(ItemType.anime)
              .overrideWith(_ExistingRepoState.new),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SourceRepositories(itemType: ItemType.anime),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('add-repo')));
    await tester.pumpAndSettle();
  }

  ShioriButton addButton(WidgetTester tester) => tester.widget<ShioriButton>(
    find.descendant(
      of: find.byType(ShioriDialog),
      matching: find.widgetWithText(ShioriButton, 'Add'),
    ),
  );

  testWidgets('a pasted protobuf index enables Add without a field error', (
    tester,
  ) async {
    await openAddDialog(tester);
    expect(addButton(tester).onPressed, isNull);

    // Pasted links often carry a trailing newline.
    await tester.enterText(
      find.byType(TextFormField),
      'https://example.test/repo/index.min.pb\n',
    );
    await tester.pump();

    expect(addButton(tester).onPressed, isNotNull);
    expect(
      tester.state<FormFieldState<String>>(find.byType(TextFormField)).hasError,
      isFalse,
    );
  });

  testWidgets('the field and Add agree on rejected links', (tester) async {
    await openAddDialog(tester);

    for (final link in [
      'ftp://example.test/index.json',
      'https://example.test/existing/index.min.json/',
    ]) {
      await tester.enterText(find.byType(TextFormField), link);
      await tester.pump();
      expect(addButton(tester).onPressed, isNull, reason: link);
    }
    expect(find.text('Repository already exists!'), findsOneWidget);
  });

  testWidgets('Add recommended adds only the missing ones that answer', (
    tester,
  ) async {
    const existing = 'https://example.test/existing/index.min.json';
    const fresh = 'https://example.test/fresh/anime_index.json';
    const down = 'https://example.test/down/anime_index.json';
    final repos = _RecordingRepoState();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          extensionsRepoStateProvider(ItemType.anime).overrideWith(() => repos),
          recommendedReposProvider(ItemType.anime).overrideWith(
            (ref) async => const [
              RecommendedRepo(name: 'Existing', url: existing),
              RecommendedRepo(name: 'Fresh', url: fresh),
              RecommendedRepo(name: 'Down', url: down),
            ],
          ),
          // The repository calls itself after its branch.
          getRepoInfosProvider(jsonUrl: fresh)
              .overrideWith((ref) async => Repo(name: 'main', jsonUrl: fresh)),
          getRepoInfosProvider(jsonUrl: down).overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          builder: BotToastInit(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SourceRepositories(itemType: ItemType.anime),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Add recommended'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(repos.saved, [
      ['Existing', 'Fresh'],
    ]);
    expect(find.textContaining('Added: Fresh'), findsOneWidget);
    expect(find.textContaining('later: Down'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });
}

class _RecordingRepoState extends _ExistingRepoState {
  final saved = <List<String?>>[];

  @override
  Future<void> set(List<Repo> value) async {
    saved.add([for (final repo in value) repo.name]);
    state = value;
  }
}

class _ExistingRepoState extends ExtensionsRepoState {
  @override
  List<Repo> build(ItemType itemType) => [
    Repo(
      name: 'Existing',
      jsonUrl: 'https://example.test/existing/index.min.json',
    ),
  ];
}
