import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

class Tokens {
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  Tokens(this.accessToken, this.refreshToken, this.expiresAt);

  bool get expired => DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 60)));

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt.toIso8601String(),
      };

  factory Tokens.fromJson(Map<String, dynamic> j) => Tokens(
        j['access_token'] as String,
        (j['refresh_token'] as String?) ?? '',
        DateTime.tryParse('${j['expires_at']}') ?? DateTime.now(),
      );

  /// Parses the response of /oauth2/token.
  factory Tokens.fromTokenResponse(Map<String, dynamic> j) => Tokens(
        j['access_token'] as String,
        (j['refresh_token'] as String?) ?? '',
        DateTime.now().add(Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 3600)),
      );
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

/// Keeps the tokens: in the keychain/keystore on phones, in the preferences on desktop
/// (used only for development).
class TokenStore {
  static const _key = 'nerdz_tokens';
  final _secure = const FlutterSecureStorage();

  bool get _useSecure => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<Tokens?> read() async {
    String? raw;
    if (_useSecure) {
      raw = await _secure.read(key: _key);
    } else {
      raw = (await SharedPreferences.getInstance()).getString(_key);
    }
    if (raw == null) return null;
    try {
      return Tokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Tokens? tokens) async {
    final raw = tokens == null ? null : jsonEncode(tokens.toJson());
    if (_useSecure) {
      if (raw == null) {
        await _secure.delete(key: _key);
      } else {
        await _secure.write(key: _key, value: raw);
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      if (raw == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, raw);
      }
    }
  }
}

/// PKCE (RFC 7636) verifier and S256 challenge.
class Pkce {
  final String verifier;
  final String challenge;

  Pkce._(this.verifier, this.challenge);

  factory Pkce.generate([Random? random]) {
    final r = random ?? Random.secure();
    final bytes = List<int>.generate(48, (_) => r.nextInt(256));
    final verifier = base64UrlEncode(bytes).replaceAll('=', '');
    return Pkce._(verifier, challengeOf(verifier));
  }

  static String challengeOf(String verifier) =>
      base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
}

/// The OAuth2 authorization code flow with PKCE against the NERDZ API.
class OAuth {
  final http.Client _http;

  OAuth([http.Client? client]) : _http = client ?? http.Client();

  static String randomState([Random? random]) {
    final r = random ?? Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => r.nextInt(256))).replaceAll('=', '');
  }

  /// The URL the user opens to log in and authorize the app.
  static Uri authorizeUrl({required String state, required String challenge}) =>
      Uri.parse('${Config.apiBase}/oauth2/authorize').replace(queryParameters: {
        'response_type': 'code',
        'client_id': Config.clientId,
        'redirect_uri': Config.redirectUri,
        'scope': Config.scope,
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      });

  /// Extracts the code from the redirect, checking the state.
  static String codeFromCallback(String callback, String state) {
    final uri = Uri.parse(callback);
    final params = uri.queryParameters;
    if (params['error'] != null) {
      throw AuthException(params['error'] == 'access_denied'
          ? 'Authorization denied'
          : 'Authorization failed: ${params['error']}');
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
    final callback = await FlutterWebAuth2.authenticate(
      url: url.toString(),
      callbackUrlScheme: Config.redirectScheme,
    );
    final code = codeFromCallback(callback, state);
    return exchange(code, pkce.verifier);
  }

  Future<Tokens> exchange(String code, String verifier) => _token({
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': Config.redirectUri,
        'code_verifier': verifier,
      });

  Future<Tokens> refresh(String refreshToken) => _token({
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
      });

  Future<Tokens> _token(Map<String, String> body) async {
    final response = await _http.post(
      Uri.parse('${Config.apiBase}/oauth2/token'),
      body: {...body, 'client_id': Config.clientId, 'client_secret': Config.clientSecret},
    );
    Map<String, dynamic> json;
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw AuthException('Unexpected answer from the server (${response.statusCode})');
    }
    if (response.statusCode != 200 || json['access_token'] == null) {
      throw AuthException('${json['error_description'] ?? json['error'] ?? json['message'] ?? 'Login failed'}');
    }
    return Tokens.fromTokenResponse(json);
  }
}
