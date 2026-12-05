import 'package:flutter/foundation.dart';

/// Build-time configuration, passed with
/// `flutter run --dart-define-from-file=config.json`
/// (copy config.example.json to config.json and fill it in).
///
/// Nothing here is secret: only public client ids. Client *secrets* must
/// never be compiled into the app; see docs/API_INTEGRATION_GUIDE.md.
class ApiConfig {
  ApiConfig._();

  /// Meta app id (Facebook Login).
  static const metaAppId = String.fromEnvironment('META_APP_ID');

  /// Instagram app id (Instagram API with Instagram Login).
  static const instagramAppId = String.fromEnvironment('INSTAGRAM_APP_ID');

  /// X OAuth 2.0 client id (public client, PKCE).
  static const xClientId = String.fromEnvironment('X_CLIENT_ID');

  static const graphApiVersion =
      String.fromEnvironment('META_GRAPH_VERSION', defaultValue: 'v23.0');

  static const defaultMastodonInstance = String.fromEnvironment(
    'MASTODON_INSTANCE',
    defaultValue: 'https://mastodon.social',
  );

  static const blueskyService = String.fromEnvironment(
    'BLUESKY_SERVICE',
    defaultValue: 'https://bsky.social',
  );

  /// Optional backend that swaps an OAuth `code` for a token when the
  /// platform requires a client secret (Instagram). If empty, the user
  /// pastes a token instead.
  static const tokenExchangeUrl = String.fromEnvironment('TOKEN_EXCHANGE_URL');

  static const _redirectOverride = String.fromEnvironment('OAUTH_REDIRECT_URI');

  /// Scheme the OAuth browser returns to on mobile.
  static const callbackScheme = 'confluo';

  /// Must be registered exactly like this in each developer portal.
  static String get redirectUri {
    if (_redirectOverride.isNotEmpty) return _redirectOverride;
    if (kIsWeb) return '${Uri.base.origin}/auth.html';
    return '$callbackScheme://oauth-callback';
  }

  /// Scheme expected by flutter_web_auth_2 for [redirectUri].
  static String get redirectScheme => Uri.parse(redirectUri).scheme;
}
