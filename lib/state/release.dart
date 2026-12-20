import 'package:flutter/services.dart';
import 'package:nerdz/config.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The version of this build, the commit it was built from and what changed in it.
///
/// The notes are the changelog F-Droid shows, bundled with the app:
/// fastlane/metadata/android/en-US/changelogs/<10*CODE + 3>.txt, where CODE is
/// MAJOR*1000000 + MINOR*1000 + PATCH (tool/version.sh). The same file is the description of the
/// GitHub release of the tag (tool/github-release.sh).
class Release {
  const new(this.version, {this.commit = Config.commit});

  final String version;

  /// The full hash, or empty for a development build.
  final String commit;

  static const repoUrl = 'https://github.com/nerdzeu/nerdz-app';
  static const releasesUrl = '$repoUrl/releases';
  static const _seenKey = 'release_seen';

  /// The release of the running app.
  static Future<Release> current() async => Release((await PackageInfo.fromPlatform()).version);

  String get shortCommit => commit.length > 7 ? commit.substring(0, 7) : commit;

  /// The commit on GitHub, null for a development build.
  String? get commitUrl => commit.isEmpty ? null : '$repoUrl/commit/$commit';

  /// The GitHub release of the tag: its notes and its packages.
  String get notesUrl => '$releasesUrl/tag/v$version';

  /// The bundled changelog of the version, null if the version is not X.Y.Z.
  String? get notesAsset {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version);
    if (m == null) return null;
    final code = int.parse(m[1]!) * 1000000 + int.parse(m[2]!) * 1000 + int.parse(m[3]!);
    return 'fastlane/metadata/android/en-US/changelogs/${code * 10 + 3}.txt';
  }

  /// What changed in this version, null when it has no changelog (a development build, often).
  Future<String?> notes([AssetBundle? bundle]) async {
    final asset = notesAsset;
    if (asset == null) return null;
    try {
      final text = (await (bundle ?? rootBundle).loadString(asset)).trim();
      return text.isEmpty ? null : text;
    } on Object catch (_) {
      return null;
    }
  }

  /// The notes to show at start, once per version: only after an update, not after the first
  /// install. [returning] tells an update from an install when no version was recorded yet, as
  /// for the versions before this one: a user already logged in has used the app before.
  Future<String?> notesAfterUpdate(SharedPreferences prefs, {required bool returning, AssetBundle? bundle}) async {
    final seen = prefs.getString(_seenKey);
    if (seen == version) return null;
    await prefs.setString(_seenKey, version);
    if (seen == null && !returning) return null;
    return await notes(bundle);
  }
}
