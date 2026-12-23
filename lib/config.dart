/// Build-time configuration, set with --dart-define (or --dart-define-from-file).
///
/// The defaults point to production; `dev/app-dev.json` points to the local stack.
class Config {
  /// Base URL of the API, without the version: https://api.nerdz.eu
  static const apiUrl = String.fromEnvironment('NERDZ_API_URL', defaultValue: 'https://api.nerdz.eu');

  /// URL of the website, used to open posts and profiles in the browser.
  static const siteUrl = String.fromEnvironment('NERDZ_SITE_URL', defaultValue: 'https://www.nerdz.eu');

  /// Where the media host (nerdzeu/nerdz-media) serves the images and videos the users upload:
  /// a link to one of its videos, alone on its line, is a player.
  static const mediaUrl = String.fromEnvironment('NERDZ_MEDIA_URL', defaultValue: 'https://i.nerdz.eu');

  /// OAuth2 client registered on NERDZ (Settings → Applications) with every scope.
  static const clientId = String.fromEnvironment('NERDZ_CLIENT_ID', defaultValue: '12');

  /// The app is a public client: the secret is not a secret, PKCE protects the code exchange.
  static const clientSecret = String.fromEnvironment('NERDZ_CLIENT_SECRET');

  /// Must match the redirect URI of the client. The scheme is registered by the app.
  static const redirectScheme = 'eu.nerdz.app';
  static const redirectUri = '$redirectScheme://oauth2redirect';

  /// Every scope: the app does everything the website does.
  static const scope = 'base:read,write';

  /// Development only: start already logged in with this access token.
  static const devAccessToken = String.fromEnvironment('NERDZ_DEV_ACCESS_TOKEN');
  static const devRefreshToken = String.fromEnvironment('NERDZ_DEV_REFRESH_TOKEN');

  /// Firebase Cloud Messaging. When the app id is empty push notifications are off and the
  /// app relies on the websocket (in foreground) and on periodic checks (in background).
  static const fcmApiKey = String.fromEnvironment('FCM_API_KEY');
  static const fcmAppId = String.fromEnvironment('FCM_APP_ID');
  static const fcmSenderId = String.fromEnvironment('FCM_SENDER_ID');
  static const fcmProjectId = String.fromEnvironment('FCM_PROJECT_ID');

  /// The commit the app was built from (git rev-parse HEAD), set by every release build
  /// (tool/release.sh, tool/linux-package.sh, the F-Droid recipe); empty in development.
  static const commit = String.fromEnvironment('NERDZ_COMMIT');

  static bool get pushEnabled => fcmAppId.isNotEmpty && fcmApiKey.isNotEmpty;

  static String get apiBase => '$apiUrl/v1';
}
