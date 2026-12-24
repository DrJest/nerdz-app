import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nerdz/api/models.dart';

/// `:name:` in a text, the way the website reads it: not part of a word, nor of a time (10:30:45).
final inlineReaction = RegExp(r'(?<![\p{L}\p{N}_]):([a-z0-9_]{2,32}):(?![\p{L}\p{N}_])', unicode: true);

/// The reactions by name, to show the `:name:` of the messages: read when the first message needs
/// them, and again when one has a name that is not there, since the users add theirs.
class ReactionSet extends ChangeNotifier {
  new(this._load);

  final Future<List<ReactionImage>> Function() _load;
  Map<String, ReactionImage> _images = const {};
  DateTime? _asked;

  /// How long an unknown name is not asked again: it may just be text.
  static const _again = Duration(minutes: 5);

  ReactionImage? operator [](String name) => _images[name];

  /// Loads the reactions if [message] has one that is not known.
  void need(String message) {
    if (inlineReaction.allMatches(message).any((m) => !_images.containsKey(m[1]))) unawaited(refresh());
  }

  /// Loads the reactions, unless it was done a moment ago.
  Future<void> refresh() async {
    final now = DateTime.now();
    if (_asked != null && now.difference(_asked!) < _again) return;
    _asked = now;
    try {
      update(await _load());
    } on Object catch (_) {
      // offline: the names are shown, and asked again by the next message
      _asked = null;
    }
  }

  /// The reactions there are now.
  void update(List<ReactionImage> images) {
    _images = {for (final i in images) i.name: i};
    notifyListeners();
  }

  /// The reactions whose name contains [query], the ones that start with it first.
  List<ReactionImage> find(String query) {
    final q = query.toLowerCase();
    final found = _images.values.where((i) => i.name.contains(q));
    return [...found.where((i) => i.name.startsWith(q)), ...found.where((i) => !i.name.startsWith(q))];
  }
}
