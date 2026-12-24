import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:nerdz/widgets/title_bar.dart';

/// The files of the other apps, dropped on the window or copied (linux/runner/files.cc).
const filesChannel = OptionalMethodChannel('eu.nerdz.app/files');

/// The images and videos among the files at [paths].
List<MediaSource> _mediaOf(List<String> paths) => [
  for (final path in paths.where((p) => isVideoName(p) || isImageName(p)))
    if (File(path) case final file when file.existsSync())
      (name: file.uri.pathSegments.last, length: file.lengthSync(), open: file.openRead),
];

/// In the text field [child], a paste of images or videos (copied files, or the image of
/// another app) uploads them into [controller]. The text is pasted as always.
class MediaPaste extends StatelessWidget {
  const new({super.key, required this.controller, required this.child});
  final TextEditingController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      hasTitleBar ? Actions(actions: {PasteTextIntent: _PasteMedia(context, controller)}, child: child) : child;
}

/// Takes the place of the paste of the text field, which is the [callingAction].
class _PasteMedia extends Action<PasteTextIntent> {
  new(this.context, this.controller);
  final BuildContext context;
  final TextEditingController controller;

  @override
  void invoke(PasteTextIntent intent) => unawaited(_paste(intent, callingAction));

  Future<void> _paste(PasteTextIntent intent, Action<PasteTextIntent>? pasteText) async {
    final files = await _copied();
    if (!context.mounted) return;
    if (files.isEmpty) {
      pasteText?.invoke(intent);
    } else {
      await uploadInto(context, controller, files);
    }
  }

  static Future<List<MediaSource>> _copied() async {
    final copied = await filesChannel.invokeMapMethod<String, Object?>('getCopied');
    if (copied?['image'] case final Uint8List png) {
      return [(name: 'image.png', length: png.length, open: () => Stream.value(png))];
    }
    return _mediaOf((copied?['files'] as List<Object?>? ?? const []).cast<String>());
  }
}

/// The images and videos dropped on [child] from another app go to [onDrop].
class MediaDropTarget extends StatefulWidget {
  const new({super.key, required this.onDrop, required this.child});

  /// Uploads what is dropped into [controller].
  new into(TextEditingController controller, {required Widget child, Key? key})
    : this(key: key, onDrop: (context, files) => uploadInto(context, controller, files), child: child);

  final Future<void> Function(BuildContext context, List<MediaSource> files) onDrop;
  final Widget child;

  @override
  State<MediaDropTarget> createState() => _MediaDropTargetState();
}

class _MediaDropTargetState extends State<MediaDropTarget> {
  /// The one under the files being dragged.
  static final _over = ValueNotifier<_MediaDropTargetState?>(null);

  @override
  void initState() {
    super.initState();
    if (hasTitleBar) filesChannel.setMethodCallHandler((call) async => _onCall(call));
  }

  @override
  void dispose() {
    if (_over.value == this) _over.value = null;
    super.dispose();
  }

  static void _onCall(MethodCall call) {
    final args = call.arguments;
    switch (call.method) {
      case 'dragMove':
        _over.value = _at(args as List<Object?>);
      case 'dragLeave':
        _over.value = null;
      case 'drop':
        final drop = args as Map<Object?, Object?>;
        _over.value = null;
        _at(drop['at']! as List<Object?>)?._drop((drop['files']! as List<Object?>).cast<String>());
    }
  }

  /// The innermost at a point of the window: none behind a dialog.
  static _MediaDropTargetState? _at(List<Object?> point) {
    final [x, y] = point.cast<double>();
    final hits = HitTestResult();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    WidgetsBinding.instance.hitTestInView(hits, Offset(x, y), view.viewId);
    return hits.path
        .map((e) => e.target)
        .whereType<RenderMetaData>()
        .map((r) => r.metaData)
        .whereType<_MediaDropTargetState>()
        .firstOrNull;
  }

  void _drop(List<String> paths) {
    final files = _mediaOf(paths);
    if (files.isEmpty) {
      showInfo(context, 'Only images and videos can be uploaded');
    } else {
      unawaited(widget.onDrop(context, files));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!hasTitleBar) return widget.child;
    return MetaData(
      metaData: this,
      behavior: HitTestBehavior.translucent,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _over,
                builder: (_, over, _) => over == this ? const _DropHint() : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DropHint extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(scheme.primary.withValues(alpha: .16), scheme.surface).withValues(alpha: .85),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.primary, width: 2),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_photo_alternate_outlined, color: scheme.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text('Drop to upload', style: TextStyle(color: scheme.primary)),
            ),
          ],
        ),
      ),
    );
  }
}
