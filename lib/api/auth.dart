import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:nerdz/api/keyring.dart';
import 'package:nerdz/config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Tokens {
  new(this.accessToken, this.refreshToken, this.expiresAt);

  factory fromJson(Map<String, dynamic> j) => Tokens(
    j['access_token'] as String,
    (j['refresh_token'] as String?) ?? '',
    DateTime.tryParse('${j['expires_at']}') ?? DateTime.now(),
  );

  /// Parses the response of /oauth2/token.
  factory fromTokenResponse(Map<String, dynamic> j) => Tokens(
    j['access_token'] as String,
    (j['refresh_token'] as String?) ?? '',
    DateTime.now().add(Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 3600)),
  );

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool get expired => DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 60)));

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toIso8601String(),
  };
}

class AuthException implements Exception {
  new(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Keeps the tokens in the secure storage of the system: the keystore on Android, the
/// keychain on iOS, the keyring (Secret Service) on Linux. On the web, which has none, in the
/// preferences (used only for development).
class TokenStore {
  static const _key = 'nerdz_tokens';
  final _secure = const FlutterSecureStorage();
  final _keyring = SecretServiceKeyring(application: 'eu.nerdz.app', label: 'NERDZ login');

  bool get _linux => !kIsWeb && Platform.isLinux;

  Future<Tokens?> read() async {
    String? raw;
    if (kIsWeb) {
      raw = (await SharedPreferences.getInstance()).getString(_key);
    } else {
      await _forgetPlainCopy();
      try {
        raw = _linux ? await _keyring.read(_key) : await _secure.read(key: _key);
      } on Exception catch (_) {
        // no keyring, or a locked one the user did not open: as if logged out
        return null;
      }
    }
    if (raw == null) return null;
    try {
      return Tokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object catch (_) {
      return null;
    }
  }

  Future<void> write(Tokens? tokens) async {
    final raw = tokens == null ? null : jsonEncode(tokens.toJson());
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      if (raw == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, raw);
      }
    } else if (_linux) {
      await _keyring.write(_key, raw);
    } else if (raw == null) {
      await _secure.delete(key: _key);
    } else {
      await _secure.write(key: _key, value: raw);
    }
  }

  /// Earlier desktop builds kept the tokens in the preferences, in plain text: removed.
  Future<void> _forgetPlainCopy() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_key)) await prefs.remove(_key);
  }
}

/// PKCE (RFC 7636) verifier and S256 challenge.
class Pkce {
  new _(this.verifier, this.challenge);

  factory generate([Random? random]) {
    final r = random ?? Random.secure();
    final bytes = List<int>.generate(48, (_) => r.nextInt(256));
    final verifier = base64UrlEncode(bytes).replaceAll('=', '');
    return Pkce._(verifier, challengeOf(verifier));
  }

  final String verifier;
  final String challenge;

  static String challengeOf(String verifier) =>
      base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
}

/// The OAuth2 authorization code flow with PKCE against the NERDZ API.
class OAuth {
  new([http.Client? client]) : _http = client ?? http.Client();

  final http.Client _http;

  static String randomState([Random? random]) {
    final r = random ?? Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => r.nextInt(256))).replaceAll('=', '');
  }

  /// The URL the user opens to log in and authorize the app.
  static Uri authorizeUrl({required String state, required String challenge}) =>
      Uri.parse('${Config.apiBase}/oauth2/authorize').replace(
        queryParameters: {
          'response_type': 'code',
          'client_id': Config.clientId,
          'redirect_uri': Config.redirectUri,
          'scope': Config.scope,
          'state': state,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
        },
      );

  /// Extracts the code from the redirect, checking the state.
  static String codeFromCallback(String callback, String state) {
    final uri = Uri.parse(callback);
    final params = uri.queryParameters;
    if (params['error'] != null) {
      throw AuthException(
        params['error'] == 'access_denied' ? 'Authorization denied' : 'Authorization failed: ${params['error']}',
      );
    }
    if (params['state'] != state) throw AuthException('Invalid state in the authorization response');
    final code = params['code'];
    if (code == null || code.isEmpty) throw AuthException('No authorization code received');
    return code;
  }

  /// Opens the NERDZ login and consent page and returns the tokens.
  Future<Tokens> login() async {
    final pkce = Pkce.generate();
    final state = randomState();
    final url = authorizeUrl(state: state, challenge: pkce.challenge);
    final callback = await FlutterWebAuth2.authenticate(url: url.toString(), callbackUrlScheme: Config.redirectScheme);
    final code = codeFromCallback(callback, state);
    return await exchange(code, pkce.verifier);
  }

  Future<Tokens> exchange(String code, String verifier) => _token({
    'grant_type': 'authorization_code',
    'code': code,
    'redirect_uri': Config.redirectUri,
    'code_verifier': verifier,
  });

  Future<Tokens> refresh(String refreshToken) => _token({'grant_type': 'refresh_token', 'refresh_token': refreshToken});

  /// Ends the tokens on the server (RFC 7009): one of the two ends both. Best effort: the user is
  /// logged out here anyway.
  Future<void> revoke(Tokens tokens) async {
    try {
      await _http
          .post(
            Uri.parse('${Config.apiBase}/oauth2/revoke'),
            body: {'token': tokens.refreshToken.isEmpty ? tokens.accessToken : tokens.refreshToken},
          )
          .timeout(const Duration(seconds: 5));
    } on Object catch (_) {}
  }

  Future<Tokens> _token(Map<String, String> body) async {
    final response = await _http.post(
      Uri.parse('${Config.apiBase}/oauth2/token'),
      body: {...body, 'client_id': Config.clientId, 'client_secret': Config.clientSecret},
    );
    // the server is restarting or has a problem: the tokens may be valid, this is not a logout
    if (response.statusCode >= 500) throw http.ClientException('Error ${response.statusCode} of the server');
    Map<String, dynamic> json;
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } on Object catch (_) {
      throw AuthException('Unexpected answer from the server (${response.statusCode})');
    }
    if (response.statusCode != 200 || json['access_token'] == null) {
      throw AuthException('${json['error_description'] ?? json['error'] ?? json['message'] ?? 'Login failed'}');
    }
    return Tokens.fromTokenResponse(json);
  }
}
