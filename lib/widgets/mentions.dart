import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:provider/provider.dart';

/// The mention being typed: an @ at the start of a word, followed by the start of a username, right
/// before the cursor.
typedef MentionQuery = ({int start, String query});

final _mentionRe = RegExp(r'(?:^|[\s(\[\]])@([^\s@\[\]]{1,30})$');

/// The mention being typed in [value], or null: the cursor must be collapsed at the end of
/// `@name`, where the @ starts a word (so that an e-mail address is not one).
MentionQuery? mentionQueryOf(TextEditingValue value) {
  final sel = value.selection;
  if (!sel.isValid || !sel.isCollapsed) return null;
  final before = value.text.substring(0, sel.baseOffset);
  final m = _mentionRe.firstMatch(before);
  if (m == null) return null;
  final query = m[1]!;
  return (start: sel.baseOffset - query.length - 1, query: query);
}

/// [value] with the mention [q] replaced by the BBCode of [username], like the website does, and
/// the cursor after it.
TextEditingValue applyMention(TextEditingValue value, MentionQuery q, String username) {
  final end = q.start + 1 + q.query.length;
  final tag = '[user]$username[/user]';
  // a space after it, unless one is already there
  final rest = value.text.substring(end);
  final insert = rest.startsWith(' ') ? tag : '$tag ';
  return TextEditingValue(
    text: value.text.replaceRange(q.start, end, insert),
    selection: TextSelection.collapsed(offset: q.start + tag.length + 1),
  );
}

/// The users whose name starts with what follows the @ being typed in [controller]; tapping one
/// writes its mention. Place it next to the text field: it is empty while no mention is typed.
class MentionSuggestions extends StatefulWidget {
  const new({super.key, required this.controller, this.maxHeight = 220});

  final TextEditingController controller;
  final double maxHeight;

  @override
  State<MentionSuggestions> createState() => _MentionSuggestionsState();
}

class _MentionSuggestionsState extends State<MentionSuggestions> {
  // the results of the searches already made: a query is never asked twice
  final _cache = <String, List<UserProfile>>{};
  Timer? _debounce;
  MentionQuery? _query;
  List<UserProfile> _users = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(MentionSuggestions old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final q = mentionQueryOf(widget.controller.value);
    if (q?.query == _query?.query && q?.start == _query?.start) return;
    _query = q;
    _debounce?.cancel();
    if (q == null) {
      if (_users.isNotEmpty) setState(() => _users = const []);
      return;
    }
    final key = q.query.toLowerCase();
    final cached = _cache[key];
    if (cached != null) {
      setState(() => _users = cached);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(key));
  }

  Future<void> _search(String key) async {
    final api = context.read<NerdzApi>();
    try {
      final users = await api.searchUsers(key);
      _cache[key] = users;
      // only the answer to what is still being typed is shown
      if (mounted && _query?.query.toLowerCase() == key) setState(() => _users = users);
    } on Object catch (_) {
      // no suggestions: the mention can still be typed
    }
  }

  void _pick(UserProfile u) {
    final q = _query;
    if (q == null) return;
    widget.controller.value = applyMention(widget.controller.value, q, u.info.username);
  }

  @override
  Widget build(BuildContext context) {
    if (_query == null || _users.isEmpty) return const SizedBox.shrink();
    // part of the text field: a tap here does not take its focus away
    return TextFieldTapRegion(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: Material(
          type: MaterialType.transparency,
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final u in _users.take(6))
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: Avatar(info: u.info, size: 28),
                  title: Text(u.info.username, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: u.fullName.isEmpty ? null : Text(u.fullName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => _pick(u),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
