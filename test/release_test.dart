import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/state/release.dart';
import 'package:nerdz/widgets/whats_new.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hash = 'b32a0777e6330159d18a174db1008defe92b0b30';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the changelog of a version is the one F-Droid shows for its x86_64 code', () {
    expect(const Release('1.0.10').notesAsset, 'fastlane/metadata/android/en-US/changelogs/10000103.txt');
    expect(const Release('2.3.4+2003004').notesAsset, 'fastlane/metadata/android/en-US/changelogs/20030043.txt');
    expect(const Release('dev').notesAsset, isNull);
  });

  test('the commit links its source code; a development build has none', () {
    const release = Release('1.0.10', commit: _hash);
    expect(release.shortCommit, 'b32a077');
    expect(release.commitUrl, 'https://github.com/nerdzeu/nerdz-app/commit/$_hash');
    expect(release.notesUrl, 'https://github.com/nerdzeu/nerdz-app/releases/tag/v1.0.10');
    // no NERDZ_COMMIT in the tests, as in development
    expect(const Release('1.0.10').commitUrl, isNull);
  });

  test('the version of pubspec.yaml has its changelog, bundled with the app', () async {
    final version = RegExp(
      '^version: *([0-9.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
    final release = Release(version);
    final notes = await release.notes();
    expect(notes, isNotNull, reason: 'write ${release.notesAsset}');
    expect(notes, File(release.notesAsset!).readAsStringSync().trim());
  });

  group('notes at start', () {
    Future<SharedPreferences> prefs([Map<String, Object> values = const {}]) {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    test('not after the first install, nor twice for a version', () async {
      final p = await prefs();
      expect(await const Release('1.0.10').notesAfterUpdate(p, returning: false), isNull);
      expect(await const Release('1.0.10').notesAfterUpdate(p, returning: true), isNull);
    });

    test('after an update', () async {
      final p = await prefs({'release_seen': '1.0.9'});
      expect(await const Release('1.0.10').notesAfterUpdate(p, returning: false), isNotNull);
      expect(await const Release('1.0.10').notesAfterUpdate(p, returning: false), isNull);
    });

    test('after an update from a version that recorded none, if the user was logged in', () async {
      expect(await const Release('1.0.10').notesAfterUpdate(await prefs(), returning: true), isNotNull);
    });

    test('none when the version has no changelog', () async {
      expect(
        await const Release('0.0.1').notesAfterUpdate(await prefs({'release_seen': '0.0.0'}), returning: true),
        isNull,
      );
    });
  });

  testWidgets('the dialog shows the notes of the version', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showWhatsNew(context, const Release('1.0.10'), 'Votes and history.'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.0.10"), findsOneWidget);
    expect(find.text('Votes and history.'), findsOneWidget);
    expect(find.text('All releases'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Votes and history.'), findsNothing);
  });
}
