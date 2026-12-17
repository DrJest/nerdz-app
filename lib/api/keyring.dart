import 'dart:async';
import 'dart:convert';

import 'package:dbus/dbus.dart';

/// The Secret Service of the desktop (GNOME Keyring, KWallet, KeePassXC…), spoken to over
/// D-Bus: https://specifications.freedesktop.org/secret-service-spec/latest/
///
/// It replaces flutter_secure_storage on Linux, whose secrets arrived empty in the keyring
/// (the login was lost at every restart). The session is "plain": the secret travels
/// unencrypted on the session bus of the user, which only the user's processes can reach;
/// the keyring stores it encrypted.
class SecretServiceKeyring {
  /// [application] tells our items apart from the others of the keyring.
  new({required this.application, required this.label, DBusClient Function()? connect})
    : _connect = connect ?? DBusClient.session;

  final String application;

  /// The name of the items, as keyring managers (Seahorse, KWalletManager) show them.
  final String label;

  final DBusClient Function() _connect;

  static const _bus = 'org.freedesktop.secrets';
  static const _service = 'org.freedesktop.Secret.Service';
  static const _collection = 'org.freedesktop.Secret.Collection';
  static const _item = 'org.freedesktop.Secret.Item';
  static const _prompt = 'org.freedesktop.Secret.Prompt';
  static const _session = 'org.freedesktop.Secret.Session';
  static const _noPrompt = '/';

  /// The value of [key], or null if there is none.
  Future<String?> read(String key) => _run((s) async {
    final items = await s.unlocked(await s.search(_attributes(key)));
    if (items.isEmpty) return null;
    final reply = await s.service.callMethod(_service, 'GetSecrets', [
      DBusArray.objectPath(items.take(1)),
      s.session,
    ], replySignature: DBusSignature('a{o(oayays)}'));
    final secrets = reply.values.first.asDict();
    if (secrets.isEmpty) return null;
    final secret = secrets.values.first.asStruct();
    return utf8.decode(secret[2].asByteArray().toList());
  });

  /// Stores [value] under [key], replacing the previous one; null removes it.
  Future<void> write(String key, String? value) => _run((s) async {
    final attributes = _attributes(key);
    if (value == null) {
      for (final item in await s.search(attributes)) {
        final reply = await DBusRemoteObject(
          s.client,
          name: _bus,
          path: item,
        ).callMethod(_item, 'Delete', [], replySignature: DBusSignature('o'));
        await s.prompt(reply.values.first.asObjectPath());
      }
      return;
    }
    final collection = await s.defaultCollection();
    final reply = await DBusRemoteObject(s.client, name: _bus, path: collection).callMethod(_collection, 'CreateItem', [
      DBusDict.stringVariant({
        'org.freedesktop.Secret.Item.Label': DBusString(label),
        'org.freedesktop.Secret.Item.Attributes': DBusDict(DBusSignature('s'), DBusSignature('s'), {
          for (final e in attributes.entries) DBusString(e.key): DBusString(e.value),
        }),
      }),
      DBusStruct([
        s.session,
        DBusArray.byte(const []),
        DBusArray.byte(utf8.encode(value)),
        const DBusString('text/plain; charset=utf8'),
      ]),
      const DBusBoolean(true), // replace the item with the same attributes
    ], replySignature: DBusSignature('oo'));
    final item = reply.values.first.asObjectPath();
    if (item.value == _noPrompt) {
      // created only after a prompt (a locked collection): no item without it
      final result = await s.prompt(reply.values[1].asObjectPath());
      if (result == null) throw const KeyringException('the keyring was not unlocked');
    }
  });

  Map<String, String> _attributes(String key) => {
    'xdg:schema': '$application.Secret',
    'application': application,
    'key': key,
  };

  Future<T> _run<T>(Future<T> Function(_Connection) body) async {
    final client = _connect();
    try {
      final service = DBusRemoteObject(client, name: _bus, path: DBusObjectPath('/org/freedesktop/secrets'));
      final opened = await service.callMethod(_service, 'OpenSession', [
        const DBusString('plain'),
        const DBusVariant(DBusString('')),
      ], replySignature: DBusSignature('vo'));
      final session = opened.values[1].asObjectPath();
      try {
        return await body(_Connection(client, service, session));
      } finally {
        await DBusRemoteObject(
          client,
          name: _bus,
          path: session,
        ).callMethod(_session, 'Close', [], replySignature: DBusSignature('')).then<void>((_) {}, onError: (_) {});
      }
    } on DBusServiceUnknownException {
      throw const KeyringException('no keyring (Secret Service) is running');
    } on DBusMethodResponseException catch (e) {
      throw KeyringException('${e.errorName}: ${e.response.values.join(' ')}');
    } finally {
      await client.close();
    }
  }
}

class _Connection {
  new(this.client, this.service, this.session);

  final DBusClient client;
  final DBusRemoteObject service;
  final DBusObjectPath session;

  Future<List<DBusObjectPath>> search(Map<String, String> attributes) async {
    final reply = await service.callMethod(SecretServiceKeyring._service, 'SearchItems', [
      DBusDict(DBusSignature('s'), DBusSignature('s'), {
        for (final e in attributes.entries) DBusString(e.key): DBusString(e.value),
      }),
    ], replySignature: DBusSignature('aoao'));
    return [...reply.values.first.asObjectPathArray(), ...reply.values[1].asObjectPathArray()];
  }

  /// [objects] unlocked, asking the user if the keyring wants it; those still locked are left out.
  Future<List<DBusObjectPath>> unlocked(List<DBusObjectPath> objects) async {
    if (objects.isEmpty) return objects;
    final reply = await service.callMethod(SecretServiceKeyring._service, 'Unlock', [
      DBusArray.objectPath(objects),
    ], replySignature: DBusSignature('aoo'));
    final done = reply.values.first.asObjectPathArray().toList();
    final result = await prompt(reply.values[1].asObjectPath());
    if (result != null && result.signature.value == 'ao') done.addAll(result.asObjectPathArray());
    return done.toSet().toList();
  }

  /// The collection new items go in (the "default" alias), unlocked.
  Future<DBusObjectPath> defaultCollection() async {
    final reply = await service.callMethod(SecretServiceKeyring._service, 'ReadAlias', [
      const DBusString('default'),
    ], replySignature: DBusSignature('o'));
    var collection = reply.values.first.asObjectPath();
    if (collection.value == SecretServiceKeyring._noPrompt) {
      // a fresh profile: the keyring creates it, asking the user for its password
      final created = await service.callMethod(SecretServiceKeyring._service, 'CreateCollection', [
        DBusDict.stringVariant({'org.freedesktop.Secret.Collection.Label': const DBusString('Login')}),
        const DBusString('default'),
      ], replySignature: DBusSignature('oo'));
      collection = created.values.first.asObjectPath();
      if (collection.value == SecretServiceKeyring._noPrompt) {
        final result = await prompt(created.values[1].asObjectPath());
        if (result == null) throw const KeyringException('no keyring was created');
        collection = result.asObjectPath();
      }
    }
    if ((await unlocked([collection])).isEmpty) throw const KeyringException('the keyring was not unlocked');
    return collection;
  }

  /// Shows [path], a prompt of the keyring (unlock, create), and waits for the user: its
  /// result, or null if dismissed. No prompt ("/") is an empty result at once.
  Future<DBusValue?> prompt(DBusObjectPath path) async {
    if (path.value == SecretServiceKeyring._noPrompt) return DBusArray.objectPath(const []);
    final object = DBusRemoteObject(client, name: SecretServiceKeyring._bus, path: path);
    final completed = DBusRemoteObjectSignalStream(
      object: object,
      interface: SecretServiceKeyring._prompt,
      name: 'Completed',
      signature: DBusSignature('bv'),
    ).first;
    await object.callMethod(SecretServiceKeyring._prompt, 'Prompt', [
      const DBusString(''),
    ], replySignature: DBusSignature(''));
    final signal = await completed;
    final dismissed = signal.values.first.asBoolean();
    return dismissed ? null : signal.values[1].asVariant();
  }
}

class KeyringException implements Exception {
  const new(this.message);
  final String message;
  @override
  String toString() => 'Keyring: $message';
}
