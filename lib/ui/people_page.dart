import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:provider/provider.dart';

/// A list of users or projects: followers, following, friends, members.
class PeoplePage extends StatefulWidget {
  const new({super.key, required this.title, required this.load});

  factory user(Info user, String what) =>
      PeoplePage(title: '${user.username} · ${what.split('/').first}', load: (api) => api.userList(user.id, what));

  factory project(Info project, String what) =>
      PeoplePage(title: '${project.name} · $what', load: (api) => api.projectList(project.id, what));

  final String title;
  final Future<List<Info>> Function(NerdzApi api) load;

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  late Future<List<Info>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.load(context.read<NerdzApi>());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<List<Info>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.error_outline,
              message: '${snap.error}',
              onRetry: () => setState(() => _future = widget.load(context.read<NerdzApi>())),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) return const EmptyState(icon: Icons.group_outlined, message: 'Nobody here');
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(indent: 72),
            itemBuilder: (context, i) => InfoTile(info: list[i]),
          );
        },
      ),
    );
  }
}

class InfoTile extends StatelessWidget {
  const new({super.key, required this.info, this.subtitle});
  final Info info;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Avatar(info: info, size: 40),
      title: Text(info.handle, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle != null
          ? Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis)
          : (info.isProject || info.name.isEmpty ? null : Text(info.name)),
      onTap: () => info.isProject ? openProject(context, info.id) : openUser(context, info.id),
    );
  }
}
