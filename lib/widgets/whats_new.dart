import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/release.dart';

/// The changelog of [release]: after an update, and from the settings.
Future<void> showWhatsNew(BuildContext context, Release release, String? notes) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text("What's new in ${release.version}"),
    content: SingleChildScrollView(child: Text(notes ?? 'This version has no release notes.')),
    actions: [
      TextButton(onPressed: () => openUrl(c, Release.releasesUrl), child: const Text('All releases')),
      FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
    ],
  ),
);
