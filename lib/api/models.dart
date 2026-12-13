// Models of the NERDZ API responses.

DateTime _time(dynamic v) {
  if (v is String) {
    final t = DateTime.tryParse(v);
    if (t != null) return t.toLocal();
  }
  return DateTime.fromMillisecondsSinceEpoch(0);
}

int _int(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);
String _str(dynamic v) => v == null ? '' : '$v';
bool _bool(dynamic v) => v == true;

/// A board: a user profile or a project.
enum BoardType { user, project }

BoardType boardTypeOf(dynamic v) => v == 'project' ? BoardType.project : BoardType.user;

/// The general information of a user or of a project (InfoTO).
class Info {
  final int id;
  final String name;
  final String username;
  final String website;
  final String image;
  final bool closed;
  final BoardType type;
  final Info? owner;

  Info({
    required this.id,
    required this.name,
    required this.username,
    required this.website,
    required this.image,
    required this.closed,
    required this.type,
    this.owner,
  });

  factory Info.fromJson(Map<String, dynamic> j) => Info(
        id: _int(j['id']),
        name: _str(j['name']),
        username: _str(j['username']),
        website: _str(j['website']),
        image: _str(j['image']),
        closed: _bool(j['closed']),
        type: boardTypeOf(j['type']),
        owner: j['owner'] is Map<String, dynamic> ? Info.fromJson(j['owner']) : null,
      );

  bool get isProject => type == BoardType.project;

  /// The name shown for the board: the username of a user, the name of a project.
  String get handle => isProject ? name : username;

  /// Avatar URL (gravatar for users), sized.
  String avatar([int size = 96]) {
    if (image.isEmpty) return '';
    if (image.contains('gravatar.com')) {
      final sep = image.contains('?') ? '&' : '?';
      return '$image${sep}s=$size&d=identicon';
    }
    return image;
  }
}

class UserRelation {
  final bool following, follower, blacklisted, whitelisted;
  final int followers, followings;

  UserRelation(this.following, this.follower, this.blacklisted, this.whitelisted, this.followers, this.followings);

  factory UserRelation.fromJson(Map<String, dynamic> j) => UserRelation(
        _bool(j['following']),
        _bool(j['follower']),
        _bool(j['blacklisted']),
        _bool(j['whitelisted']),
        _int(j['followers']),
        _int(j['followings']),
      );

  UserRelation copyWith({bool? following, bool? blacklisted, bool? whitelisted}) => UserRelation(
        following ?? this.following,
        follower,
        blacklisted ?? this.blacklisted,
        whitelisted ?? this.whitelisted,
        followers + ((following ?? this.following) == this.following ? 0 : ((following ?? false) ? 1 : -1)),
        followings,
      );
}

/// A user profile: /users/{id}, /me
class UserProfile {
  final Info info;
  final Map<String, String> contacts;
  final String fullName;
  final DateTime? birthday;
  final bool online;
  final String biography;
  final List<String> quotes;
  final List<String> interests;
  final String timezone;
  final UserRelation? relation;

  UserProfile({
    required this.info,
    required this.contacts,
    required this.fullName,
    required this.birthday,
    required this.online,
    required this.biography,
    required this.quotes,
    required this.interests,
    required this.timezone,
    this.relation,
  });

  factory UserProfile.fromJson(Map<String, dynamic> j) {
    final personal = (j['personal'] as Map<String, dynamic>?) ?? {};
    final contacts = <String, String>{};
    (j['contacts'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (v is String && v.trim().isNotEmpty) contacts[k] = v.trim();
    });
    final birthday = personal['birthday'] == null ? null : _time(personal['birthday']);
    return UserProfile(
      info: Info.fromJson(j['info'] as Map<String, dynamic>),
      contacts: contacts,
      fullName: '${_str(personal['name'])} ${_str(personal['surname'])}'.trim(),
      birthday: birthday != null && birthday.year > 1900 ? birthday : null,
      online: _bool(personal['online']),
      biography: _str(personal['biography']),
      quotes: ((personal['quotes'] as List?) ?? []).map(_str).where((q) => q.trim().isNotEmpty).toList(),
      interests: ((personal['interests'] as List?) ?? []).map(_str).toList(),
      timezone: _str(personal['timezone']),
      relation: j['relation'] is Map<String, dynamic> ? UserRelation.fromJson(j['relation']) : null,
    );
  }
}

class ProjectDetails {
  final String description, goal, website, photo;
  final bool private, visible, open;
  final DateTime creationTime;
  final int members, followers;
  final bool following, member, owner;

  ProjectDetails({
    required this.description,
    required this.goal,
    required this.website,
    required this.photo,
    required this.private,
    required this.visible,
    required this.open,
    required this.creationTime,
    required this.members,
    required this.followers,
    required this.following,
    required this.member,
    required this.owner,
  });

  factory ProjectDetails.fromJson(Map<String, dynamic> j) => ProjectDetails(
        description: _str(j['description']),
        goal: _str(j['goal']),
        website: _str(j['website']),
        photo: _str(j['photo']),
        private: _bool(j['private']),
        visible: _bool(j['visible']),
        open: _bool(j['open']),
        creationTime: _time(j['creationTime']),
        members: _int(j['members']),
        followers: _int(j['followers']),
        following: _bool(j['following']),
        member: _bool(j['member']),
        owner: _bool(j['owner']),
      );
}

class ProjectProfile {
  final Info info;
  final ProjectDetails? details;

  ProjectProfile(this.info, this.details);

  factory ProjectProfile.fromJson(Map<String, dynamic> j) => ProjectProfile(
        Info.fromJson(j['info'] as Map<String, dynamic>),
        j['details'] is Map<String, dynamic> ? ProjectDetails.fromJson(j['details']) : null,
      );
}

/// A post on a user board or on a project.
class Post {
  final int hpid;
  final int pid;
  String message;
  final DateTime time;
  final String lang;
  final bool news;
  final bool closed;
  final Info from;
  final Info to;
  int rate;
  final int revisions;
  int comments;
  int bookmarkers;
  int lurkers;
  final String url;
  final BoardType type;
  final bool canComment;
  bool canBookmark;
  bool canLurk;
  final bool canEdit;
  final bool canDelete;
  int vote;
  bool locked;

  Post({
    required this.hpid,
    required this.pid,
    required this.message,
    required this.time,
    required this.lang,
    required this.news,
    required this.closed,
    required this.from,
    required this.to,
    required this.rate,
    required this.revisions,
    required this.comments,
    required this.bookmarkers,
    required this.lurkers,
    required this.url,
    required this.type,
    required this.canComment,
    required this.canBookmark,
    required this.canLurk,
    required this.canEdit,
    required this.canDelete,
    required this.vote,
    required this.locked,
  });

  factory Post.fromJson(Map<String, dynamic> j) => Post(
        hpid: _int(j['hpid']),
        pid: _int(j['pid']),
        message: _str(j['message']),
        time: _time(j['time']),
        lang: _str(j['lang']),
        news: _bool(j['news']),
        closed: _bool(j['closed']),
        from: Info.fromJson(j['from'] as Map<String, dynamic>),
        to: Info.fromJson(j['to'] as Map<String, dynamic>),
        rate: _int(j['rate']),
        revisions: _int(j['revisions']),
        comments: _int(j['comments']),
        bookmarkers: _int(j['bookmarkers']),
        lurkers: _int(j['lurkers']),
        url: _str(j['url']),
        type: boardTypeOf(j['type']),
        canComment: _bool(j['canComment']),
        canBookmark: _bool(j['canBookmark']),
        canLurk: _bool(j['canLurk']),
        canEdit: _bool(j['canEdit']),
        canDelete: _bool(j['canDelete']),
        vote: _int(j['vote']),
        locked: _bool(j['locked']),
      );

  bool get isProject => type == BoardType.project;
  bool get bookmarked => !canBookmark;
  bool get lurked => !canLurk;

  /// The post is on the board of its author (not written on someone else's profile).
  bool get onOwnBoard => !isProject && from.id == to.id;
}

class Comment {
  final int hcid;
  final int hpid;
  String message;
  final DateTime time;
  final Info from;
  final Info to;
  final bool canEdit;
  final bool canDelete;
  int rate;
  int vote;

  Comment({
    required this.hcid,
    required this.hpid,
    required this.message,
    required this.time,
    required this.from,
    required this.to,
    required this.canEdit,
    required this.canDelete,
    required this.rate,
    required this.vote,
  });

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
        hcid: _int(j['hcid']),
        hpid: _int(j['hpid']),
        message: _str(j['message']),
        time: _time(j['time']),
        from: Info.fromJson(j['from'] as Map<String, dynamic>),
        to: Info.fromJson(j['to'] as Map<String, dynamic>),
        canEdit: _bool(j['canEdit']),
        canDelete: _bool(j['canDelete']),
        rate: _int(j['rate']),
        vote: _int(j['vote']),
      );
}

/// The last message of a conversation (/me/pms).
class Conversation {
  final Info from;
  final Info to;
  final String lastMessage;
  final DateTime time;
  final bool toRead;

  Conversation(this.from, this.to, this.lastMessage, this.time, this.toRead);

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        Info.fromJson(j['from'] as Map<String, dynamic>),
        Info.fromJson(j['to'] as Map<String, dynamic>),
        _str(j['lastMessage']),
        _time(j['time']),
        _bool(j['toRead']),
      );

  /// The other user of the conversation.
  Info other(int me) => from.id == me ? to : from;

  /// True when the conversation has messages sent to me that I have not read yet.
  bool unread(int me) => toRead;
}

class Pm {
  final int pmid;
  final Info from;
  final Info to;
  final String message;
  final DateTime time;
  final bool toRead;
  final bool canDelete;

  Pm(this.pmid, this.from, this.to, this.message, this.time, this.toRead, this.canDelete);

  factory Pm.fromJson(Map<String, dynamic> j) => Pm(
        _int(j['pmid']),
        Info.fromJson(j['from'] as Map<String, dynamic>),
        Info.fromJson(j['to'] as Map<String, dynamic>),
        _str(j['message']),
        _time(j['time']),
        _bool(j['toRead']),
        _bool(j['canDelete']),
      );
}

class NotificationItem {
  final String type;
  final int? fromId;
  final String fromName;
  final BoardType boardType;
  final int boardId;
  final String boardName;
  final int pid;
  final int hpid;
  final DateTime time;
  bool read;
  final int count;
  final List<String> others;

  NotificationItem({
    required this.type,
    required this.fromId,
    required this.fromName,
    required this.boardType,
    required this.boardId,
    required this.boardName,
    required this.pid,
    required this.hpid,
    required this.time,
    required this.read,
    required this.count,
    required this.others,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> j) {
    final from = j['from'] as Map<String, dynamic>?;
    final board = (j['board'] as Map<String, dynamic>?) ?? {};
    return NotificationItem(
      type: _str(j['type']),
      fromId: from == null ? null : _int(from['id']),
      fromName: from == null ? '' : _str(from['username']),
      boardType: boardTypeOf(board['type']),
      boardId: _int(board['id']),
      boardName: _str(board['name']),
      pid: _int(j['pid']),
      hpid: _int(j['hpid']),
      time: _time(j['time']),
      read: _bool(j['read']),
      count: _int(j['count']),
      others: ((j['others'] as List?) ?? []).map(_str).toList(),
    );
  }

  bool get isPost => pid != 0;
}

class Counts {
  final int notifications;
  final int pms;

  const Counts(this.notifications, this.pms);

  factory Counts.fromJson(Map<String, dynamic> j) => Counts(_int(j['notifications']), _int(j['pms']));

  int get total => notifications + pms;
}
