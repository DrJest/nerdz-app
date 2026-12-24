import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:provider/provider.dart';

/// The user's own avatar, with a pencil: a tap changes or removes the profile picture.
class AvatarEditor extends StatefulWidget {
  const new({super.key, required this.info, this.size = 72, this.onChanged});

  final Info info;
  final double size;

  /// Called once the picture changed, besides [AppState.refreshMe].
  final Future<void> Function()? onChanged;

  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  bool _busy = false;

  Future<void> _menu() async {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Change picture'),
              onTap: () => Navigator.of(context).pop(false),
            ),
            if (!widget.info.hasDefaultAvatar)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove picture'),
                onTap: () => Navigator.of(context).pop(true),
              ),
          ],
        ),
      ),
    );
    if (remove == null || !mounted) return;
    final api = context.read<NerdzApi>();
    await _run(remove ? api.removeAvatar : () => _pick(api));
  }

  /// False when the user picked nothing.
  Future<bool> _pick(NerdzApi api) async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return false;
    final length = await file.length() ?? 0;
    if (length > maxImageBytes) {
      throw ApiException(413, '${file.name}: too large (max ${maxImageBytes ~/ (1024 * 1024)} MB)');
    }
    await api.setAvatar(file.name, length, file.readAsByteStream);
    return true;
  }

  Future<void> _run(Future<Object?> Function() change) async {
    final app = context.read<AppState>();
    setState(() => _busy = true);
    try {
      if (await change() == false) return;
      await app.refreshMe();
      await widget.onChanged?.call();
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Change your profile picture',
      child: Stack(
        alignment: Alignment.center,
        children: [
          Avatar(info: widget.info, size: widget.size, onTap: _busy ? null : () => unawaited(_menu())),
          if (_busy) const CircularProgressIndicator(strokeWidth: 3),
          Positioned(
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 2),
                ),
                child: Icon(Icons.edit, size: 13, color: scheme.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
