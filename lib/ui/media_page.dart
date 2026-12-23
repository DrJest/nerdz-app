import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/media_drop.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:provider/provider.dart';

/// The images and videos of a user, as the website's /user.media: the ones of their posts and
/// comments that the reader can read, each with its post. The user's own are all of them, from
/// the media host: uploaded, copied, deleted here.
class MediaPage extends StatefulWidget {
  const new({super.key, required this.user});
  final Info user;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  static const _page = 24;

  final _files = <MediaFile>[];
  bool _loading = false;
  bool _more = true;
  Object? _error;

  /// The uploads in progress: what the page says about them.
  String _status = '';

  NerdzApi get api => context.read<NerdzApi>();
  late final bool _mine = widget.user.id == context.read<AppState>().myId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _files.clear();
        _more = true;
      }
    });
    try {
      final older = _files.isEmpty ? null : _files.last.id;
      final page = _mine
          ? await api.myMedia(older: older, n: _page)
          : await api.userMedia(widget.user.id, older: older);
      if (!mounted) return;
      setState(() {
        _files.addAll(page);
        _more = page.length >= _page;
      });
      for (final f in page.where((f) => f.processing)) {
        unawaited(_watch(f.id));
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Follows a video being converted until it is ready (or failed).
  Future<void> _watch(String id) async {
    while (mounted) {
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      try {
        final f = await api.mediaFile(id);
        if (!f.processing) {
          _replace(f);
          return;
        }
      } on Object catch (_) {
        return;
      }
    }
  }

  void _replace(MediaFile f) {
    if (!mounted) return;
    setState(() {
      final i = _files.indexWhere((x) => x.id == f.id);
      if (i >= 0) _files[i] = f;
    });
  }

  Future<void> _upload() async {
    final picked = await FilePicker.pickFiles(type: FileType.media);
    if (picked.isEmpty || !mounted) return;
    final files = <MediaSource>[];
    for (final p in picked) {
      files.add((name: p.name, length: await p.length() ?? 0, open: p.readAsByteStream));
    }
    await _uploadAll(files);
  }

  Future<void> _uploadAll(List<MediaSource> files) async {
    // one group at a time
    if (_status.isNotEmpty) return;
    for (final (i, f) in files.indexed) {
      if (!mounted) return;
      setState(() => _status = '${files.length > 1 ? '${i + 1}/${files.length} ' : ''}Uploading ${f.name}…');
      try {
        final limit = isVideoName(f.name) ? maxVideoBytes : maxImageBytes;
        if (f.length > limit) throw ApiException(413, '${f.name}: too large (max ${limit ~/ (1024 * 1024)} MB)');
        final file = await api.uploadMedia(f.name, f.length, f.open);
        if (!mounted) return;
        setState(() => _files.insert(0, file));
        if (file.processing) unawaited(_watch(file.id));
      } on Object catch (e) {
        if (mounted) showError(context, e);
      }
    }
    if (mounted) setState(() => _status = '');
  }

  Future<void> _delete(MediaFile f) async {
    if (!await confirm(
      context,
      'Delete this ${f.isVideo ? 'video' : 'image'}?',
      body: 'It disappears from every post and message that shows it. This cannot be undone.',
    )) {
      return;
    }
    try {
      await api.deleteMedia(f.id);
      if (mounted) setState(() => _files.removeWhere((x) => x.id == f.id));
    } on Object catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _open(MediaFile f) {
    if (!f.ready) return;
    if (f.isVideo) {
      unawaited(openUrl(context, f.url));
    } else {
      openImage(context, f.url);
    }
  }

  Future<void> _actions(MediaFile f) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                [
                  fullTime(f.createdAt),
                  if (f.size > 0) fileSize(f.size),
                  if (f.width > 0) '${f.width}×${f.height}',
                  if (f.isVideo && f.duration > 0) videoDuration(f.duration),
                ].join(' · '),
                style: TextStyle(color: Theme.of(c).hintColor),
              ),
            ),
            if (f.ready)
              ListTile(
                leading: Icon(f.isVideo ? Icons.play_circle_outline : Icons.image_outlined),
                title: Text(f.isVideo ? 'Play' : 'Open'),
                onTap: () => Navigator.pop(c, 'open'),
              ),
            if (f.postPid > 0)
              ListTile(
                leading: const Icon(Icons.article_outlined),
                title: const Text('Go to the post'),
                onTap: () => Navigator.pop(c, 'post'),
              ),
            if (f.ready)
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Copy link'),
                onTap: () => Navigator.pop(c, 'copy'),
              ),
            if (_mine)
              ListTile(
                leading: Icon(Icons.delete_outline, color: Theme.of(c).colorScheme.error),
                title: Text('Delete', style: TextStyle(color: Theme.of(c).colorScheme.error)),
                onTap: () => Navigator.pop(c, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'open':
        _open(f);
      case 'post':
        openPostRef(
          context,
          f.postProject ? BoardType.project : BoardType.user,
          f.postBoardId,
          f.postPid,
          boardName: f.postBoard,
        );
      case 'copy':
        await Clipboard.setData(ClipboardData(text: f.url));
        if (mounted) showInfo(context, 'Link copied');
      case 'delete':
        await _delete(f);
    }
  }

  @override
  Widget build(BuildContext context) =>
      _mine ? MediaDropTarget(onDrop: (_, files) => _uploadAll(files), child: _content()) : _content();

  Widget _content() {
    final muted = TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5);
    return Scaffold(
      appBar: AppBar(
        title: ColumnTitle(_mine ? 'My media' : 'Media of ${widget.user.username}'),
        actions: columnActions(context),
      ),
      floatingActionButton: _mine
          ? FloatingActionButton(
              tooltip: 'Upload images or videos',
              onPressed: _status.isEmpty ? _upload : null,
              child: const Icon(Icons.add_photo_alternate_outlined),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (_mine)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Text(
                    'Others see only the images and videos of your posts and comments that they can read; '
                    'here you see all of yours. Images up to 20 MB, videos up to 100 MB and 60 seconds, '
                    'without their metadata (location, camera, dates).',
                    style: muted,
                  ),
                ),
              ),
            if (_status.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: Row(
                    children: [
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_status)),
                    ],
                  ),
                ),
              ),
            if (_files.isEmpty && !_loading)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: _error == null ? Icons.photo_library_outlined : Icons.error_outline,
                  message: _error != null
                      ? '$_error'
                      : (_mine ? 'You have not uploaded anything yet' : 'No images or videos in public posts yet'),
                  onRetry: _error == null ? null : () => _load(reset: true),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(8),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: _files.length,
                  itemBuilder: (context, i) {
                    final f = _files[i];
                    return Semantics(
                      button: true,
                      label: '${f.isVideo ? 'Video' : 'Image'} of ${fullTime(f.createdAt)}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => f.ready ? _open(f) : _actions(f),
                        onLongPress: () => _actions(f),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              MediaThumbnail(f),
                              Positioned(
                                top: 0,
                                right: 0,
                                child: IconButton(
                                  tooltip: 'More',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(backgroundColor: Colors.black38),
                                  icon: const Icon(Icons.more_vert, size: 18, color: Colors.white),
                                  onPressed: () => _actions(f),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_more && _files.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 80),
                  child: Center(
                    child: TextButton(onPressed: _load, child: const Text('More')),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
