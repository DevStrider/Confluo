import '../../core/config/api_config.dart';
import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../api_client.dart';
import '../oauth/oauth_browser.dart';
import 'social_source.dart';

/// Mastodon (any instance). Free, and the client app registers itself on
/// each instance at runtime, so no developer-portal setup is needed.
class MastodonSource implements SocialSource {
  MastodonSource(this._api, [this._browser = const OAuthBrowser()]);

  final ApiClient _api;
  final OAuthBrowser _browser;

  @override
  SocialPlatform get platform => SocialPlatform.mastodon;

  @override
  bool get oauthAvailable => true;

  @override
  String get oauthHint => '';

  @override
  List<CredentialField> get manualFields => const [CredentialField.instanceUrl, CredentialField.accessToken];

  @override
  String get manualHelp =>
      'On your instance open Preferences > Development > New application (scope: read), '
      'then paste "Your access token" here.';

  static String normaliseInstance(String? raw) {
    var s = (raw == null || raw.trim().isEmpty) ? ApiConfig.defaultMastodonInstance : raw.trim();
    if (!s.startsWith('http')) s = 'https://$s';
    return s.replaceAll(RegExp(r'/+$'), '');
  }

  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) async {
    final instance = normaliseInstance(instanceUrl);

    // 1. Register Confluo as an app on this instance.
    final app =
        await _api.postForm(Uri.parse('$instance/api/v1/apps'), {
              'client_name': 'Confluo',
              'redirect_uris': ApiConfig.redirectUri,
              'scopes': 'read',
              'website': 'https://github.com/DevStrider/Confluo',
            })
            as Map<String, dynamic>;

    // 2. Authorization code + PKCE in the browser.
    final state = randomString(24);
    final pkce = Pkce.generate();
    final url = Uri.parse('$instance/oauth/authorize').replace(
      queryParameters: {
        'response_type': 'code',
        'client_id': app['client_id'] as String,
        'redirect_uri': ApiConfig.redirectUri,
        'scope': 'read',
        'state': state,
        'code_challenge': pkce.challenge,
        'code_challenge_method': 'S256',
      },
    );
    final params = await _browser.authorize(url, state: state);

    // 3. Swap the code for a token. The per-install client secret is fine
    // to use here: it was issued to this install only.
    final token =
        await _api.postForm(Uri.parse('$instance/oauth/token'), {
              'grant_type': 'authorization_code',
              'code': params['code'] ?? '',
              'client_id': app['client_id'] as String,
              'client_secret': app['client_secret'] as String,
              'redirect_uri': ApiConfig.redirectUri,
              'code_verifier': pkce.verifier,
              'scope': 'read',
            })
            as Map<String, dynamic>;
    return _account(instance, token['access_token'] as String);
  }

  @override
  Future<SocialAccount> connectManually(ManualCredentials c) =>
      _account(normaliseInstance(c.instanceUrl), c.accessToken!.trim());

  Future<SocialAccount> _account(String instance, String token) async {
    final me =
        await _api.getJson(
              Uri.parse('$instance/api/v1/accounts/verify_credentials'),
              headers: {'Authorization': 'Bearer $token'},
            )
            as Map<String, dynamic>;
    final host = Uri.parse(instance).host;
    final id = me['id'] as String;
    return SocialAccount(
      id: SocialAccount.makeId(platform, '$host/$id'),
      platform: platform,
      handle: '@${me['acct']}@$host',
      displayName: _displayName(me),
      avatarUrl: me['avatar'] as String?,
      accessToken: token,
      instanceUrl: instance,
      platformUserId: id,
      connectedAt: DateTime.now(),
    );
  }

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    final instance = account.instanceUrl ?? ApiConfig.defaultMastodonInstance;
    final list =
        await _api.getJson(
              Uri.parse('$instance/api/v1/timelines/home?limit=${limit.clamp(1, 40)}'),
              headers: {'Authorization': 'Bearer ${account.accessToken}'},
            )
            as List;
    final host = Uri.parse(instance).host;

    final posts = <Post>[];
    for (final raw in list.cast<Map<String, dynamic>>()) {
      // Boosts wrap the original status in `reblog`.
      final s = (raw['reblog'] as Map<String, dynamic>?) ?? raw;
      final author = s['account'] as Map<String, dynamic>;
      final acct = author['acct'] as String;
      posts.add(
        Post(
          id: raw['id'] as String,
          platform: platform,
          accountId: account.id,
          authorName: _displayName(author),
          authorHandle: acct.contains('@') ? '@$acct' : '@$acct@$host',
          authorAvatarUrl: author['avatar'] as String?,
          text: stripHtml(s['content'] as String? ?? ''),
          media: [
            for (final m in (s['media_attachments'] as List).cast<Map<String, dynamic>>())
              PostMedia(
                url: m['url'] as String,
                type: m['type'] == 'image' ? MediaType.image : MediaType.video,
                previewUrl: m['preview_url'] as String?,
              ),
          ],
          createdAt: DateTime.parse(raw['created_at'] as String),
          permalink: s['url'] as String?,
          likeCount: s['favourites_count'] as int?,
          commentCount: s['replies_count'] as int?,
          shareCount: s['reblogs_count'] as int?,
        ),
      );
    }
    return FeedResult(posts);
  }

  static String _displayName(Map<String, dynamic> a) {
    final name = a['display_name'] as String? ?? '';
    return name.isEmpty ? a['username'] as String : name;
  }

  /// Mastodon content is HTML; the feed shows plain text.
  static String stripHtml(String html) =>
      html
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</p>\s*<p>', caseSensitive: false), '\n\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .trim();
}
