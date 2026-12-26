import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/preview/copy_library_dialog.dart';
import 'package:mangayomi/services/preview_library_copy.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets('copies the library, then offers to restart', (tester) async {
    final temp = Directory.systemTemp.createTempSync('copy_dialog');
    addTearDown(() => temp.deleteSync(recursive: true));
    final live = p.join(temp.path, 'live');
    void write(List<String> path) => File(p.joinAll([live, ...path]))
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    write(['Documents', 'Mangayomi', 'databases', 'mangayomiDb.isar']);
    write(['Documents', 'Mangayomi', 'downloads', '1.jpg']);
    final profile = PreviewProfile(Directory(p.join(temp.path, 'profile')));
    var restarts = 0;

    // Each step of the file work needs a turn of the real event loop.
    Future<void> settle(Finder expected) async {
      for (var i = 0; i < 200 && !tester.any(expected); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CopyLibraryDialog(
            profile: profile,
            source: LibrarySource.inFolder(Directory(live)),
            restart: () async => restarts++,
          ),
        ),
      ),
    );
    await settle(find.text('Also copy downloads'));
    expect(find.text('From $live'), findsOneWidget);
    expect(find.text('Also copy downloads'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await settle(find.text('Library copied'));
    expect(find.text('Library copied'), findsOneWidget);
    expect(profile.lastSource, live);

    await tester.tap(find.text('Restart now'));
    await tester.pump();
    expect(restarts, 1);
  });
}
