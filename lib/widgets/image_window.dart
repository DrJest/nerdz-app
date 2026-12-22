import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/util.dart';

/// Shows the image at [url] in a window over the wide layout, which fades behind it. It is as
/// large as the image, if there is room.
Future<void> showImageWindow(BuildContext context, String url) => showDialog<void>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: .75),
  builder: (context) => Dialog(
    clipBehavior: Clip.antiAlias,
    insetPadding: const EdgeInsets.all(40),
    // the default is wider than many images
    constraints: const BoxConstraints(),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: _ImageWindow(url),
  ),
);

class _ImageWindow extends StatelessWidget {
  const new(this.url);
  final String url;

  static const _barHeight = 48.0;

  /// The same on the sides and at the bottom.
  static const _frame = 12.0;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(_frame, _barHeight, _frame, _frame),
        child: ConstrainedBox(
          // room for the buttons
          constraints: const BoxConstraints(minWidth: 88, minHeight: 64),
          child: InteractiveViewer(
            maxScale: 6,
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (_, _) => const Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()),
                errorWidget: (_, _, _) => const SizedBox(
                  width: 320,
                  height: 200,
                  child: EmptyState(icon: Icons.broken_image_outlined, message: 'The image does not load'),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: _barHeight,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Open in browser',
              icon: const Icon(Icons.open_in_browser),
              onPressed: () => openUrl(context, url),
            ),
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 4),
          ],
        ),
      ),
    ],
  );
}
