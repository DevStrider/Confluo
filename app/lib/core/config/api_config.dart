/// Build-time configuration, passed with
/// `flutter run --dart-define-from-file=config.json`
/// (copy config.example.json to config.json). The defaults work on the iOS
/// Simulator with the server running on the same Mac.
///
/// Nothing here is secret: the Twitch and Tumblr keys live on the server.
class ApiConfig {
  ApiConfig._();

  /// Where the Confluo server (`server/`) runs.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:3000');

  /// The domain Twitch's embedded player is told it runs on.
  static const twitchEmbedParent = String.fromEnvironment('TWITCH_EMBED_PARENT', defaultValue: 'localhost');

  /// URL scheme the server redirects to after a login.
  static const callbackScheme = 'confluo';
}
