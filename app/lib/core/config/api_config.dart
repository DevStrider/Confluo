/// Build-time configuration, passed with
/// `flutter run --dart-define-from-file=config.json`
/// (copy config.example.json to config.json and fill it in).
///
/// Nothing here is secret. The Twitch and Tumblr keys live only on the
/// Confluo server (`server/.env`).
class ApiConfig {
  ApiConfig._();

  /// The Confluo server. On the Android emulator the host machine is
  /// `http://10.0.2.2:3000`.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:3000');

  /// Twitch only plays embeds on a page whose host is listed as `parent`.
  static const twitchEmbedParent = String.fromEnvironment('TWITCH_EMBED_PARENT', defaultValue: 'localhost');

  /// Scheme the server's login redirect returns to (`confluo://auth?...`).
  static const callbackScheme = 'confluo';
}
