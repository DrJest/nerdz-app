import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/api/auth.dart';
import 'package:nerdz/config.dart';

void main() {
  test('PKCE S256 challenge matches RFC 7636 appendix B', () {
    expect(
      Pkce.challengeOf('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  test('PKCE verifier is url safe and 43-128 characters', () {
    final p = Pkce.generate(Random(1));
    expect(p.verifier.length, inInclusiveRange(43, 128));
    expect(RegExp(r'^[A-Za-z0-9\-_]+$').hasMatch(p.verifier), isTrue);
    expect(p.challenge, Pkce.challengeOf(p.verifier));
  });

  test('authorize url carries client, scope, state and challenge', () {
    final u = OAuth.authorizeUrl(state: 'st', challenge: 'ch');
    expect(u.path, endsWith('/v1/oauth2/authorize'));
    expect(u.queryParameters, {
      'response_type': 'code',
      'client_id': Config.clientId,
      'redirect_uri': 'eu.nerdz.app://oauth2redirect',
      'scope': 'base:read,write',
      'state': 'st',
      'code_challenge': 'ch',
      'code_challenge_method': 'S256',
    });
  });

  group('callback', () {
    test('returns the code (osin adds a slash before the query)', () {
      expect(OAuth.codeFromCallback('eu.nerdz.app://oauth2redirect/?code=abc&state=xyz', 'xyz'), 'abc');
    });

    test('rejects a different state', () {
      expect(
        () => OAuth.codeFromCallback('eu.nerdz.app://oauth2redirect?code=abc&state=bad', 'xyz'),
        throwsA(isA<AuthException>()),
      );
    });

    test('reports a denied authorization', () {
      expect(
        () => OAuth.codeFromCallback('eu.nerdz.app://oauth2redirect?error=access_denied&state=xyz', 'xyz'),
        throwsA(isA<AuthException>().having((e) => '$e', 'message', contains('denied'))),
      );
    });
  });
}
