import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:provider/provider.dart';

/// Shows who voted a post or a comment: [load] gets the votes.
Future<void> showVotes(BuildContext context, Future<List<Vote>> Function(NerdzApi api) load) {
  final votes = load(context.read<NerdzApi>());
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: FutureBuilder<List<Vote>>(
        future: votes,
        builder: (context, snap) {
          if (snap.hasError) return EmptyState(icon: Icons.error_outline, message: '${snap.error}');
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final list = snap.data!;
          if (list.isEmpty) return const EmptyState(icon: Icons.thumbs_up_down_outlined, message: 'No votes yet');
          final up = list.where((v) => v.vote > 0).length;
          return VotesList(votes: list, title: '$up up · ${list.length - up} down');
        },
      ),
    ),
  );
}

/// The voters, the upvotes first.
class VotesList extends StatelessWidget {
  const new({super.key, required this.votes, required this.title});
  final List<Vote> votes;
  final String title;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final sorted = [...votes]..sort((a, b) => b.vote.compareTo(a.vote));
    return ListView(
      shrinkWrap: true,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final v in sorted)
          ListTile(
            leading: Avatar(info: v.user, size: 36),
            title: Text(v.user.username),
            trailing: Icon(
              v.vote > 0 ? Icons.arrow_upward : Icons.arrow_downward,
              color: v.vote > 0 ? nc.good : nc.bad,
              semanticLabel: v.vote > 0 ? 'upvote' : 'downvote',
            ),
            onTap: () {
              Navigator.of(context).pop();
              openUser(context, v.user.id);
            },
          ),
      ],
    );
  }
}

/// The versions of an edited post or comment: the current one first, then the earlier ones.
class RevisionsPage extends StatefulWidget {
  const new({super.key, required this.title, required this.current, required this.load});

  final String title;

  /// The message as it is now.
  final String current;
  final Future<List<Revision>> Function(NerdzApi api) load;

  @override
  State<RevisionsPage> createState() => _RevisionsPageState();
}

class _RevisionsPageState extends State<RevisionsPage> {
  late Future<List<Revision>> _revisions;

  @override
  void initState() {
    super.initState();
    _revisions = widget.load(context.read<NerdzApi>());
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.nc.muted, fontSize: 12.5);
    return Scaffold(
      appBar: AppBar(title: ColumnTitle(widget.title)),
      body: FutureBuilder<List<Revision>>(
        future: _revisions,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.error_outline,
              message: '${snap.error}',
              onRetry: () => setState(() => _revisions = widget.load(context.read<NerdzApi>())),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final earlier = snap.data!.reversed.toList();
          Widget version(String label, String message) => Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(label, style: muted),
                  const SizedBox(height: 6),
                  MessageView(message),
                ],
              ),
            ),
          );
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              version('Current version', widget.current),
              for (final r in earlier)
                version(
                  r.revNo == 1 ? 'Original · ${fullTime(r.time)}' : 'Version ${r.revNo} · ${fullTime(r.time)}',
                  r.message,
                ),
            ],
          );
        },
      ),
    );
  }
}
