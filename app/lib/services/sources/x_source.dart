import '../../core/config/api_config.dart';
import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../api_client.dart';
import '../oauth/oauth_browser.dart';
import 'social_source.dart';

/// X (Twitter) API v2 with OAuth 2.0 Authorization Code + PKCE.
///
/// X is a public client here (no secret), so the whole flow runs in the app.
/// Reading the home timeline is billed per post under X's pay-per-use
/// pricing; see docs/API_PRICING.md.
class XSource implements SocialSource {
  XSource(this._api, [this._browser = const OAuthBrowser()]);

  final ApiClient _api;
  final OAuthBrowser _browser;

  static const _scopes = 'tweet.read users.read offline.access';

  @override
  SocialPlatform get platform => SocialPlatform.x;

  @override
  bool get oauthAvailable => ApiConfig.xClientId.isNotEmpty;

  @override
  String get oauthHint => 'Set X_CLIENT_ID in config.json to enable X login.';

  @override
  List<CredentialField> get manualFields => const [CredentialField.accessToken];

  @override
  String get manualHelp =>
      'Paste an OAuth 2.0 user access token (scopes tweet.read users.read). An app-only bearer '
      'token cannot read a home timeline.';

  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) async {
    final state = randomString(24);
    final pkce = Pkce.generate();
    final url = Uri.https('x.com', '/i/oauth2/authorize', {
      'response_type': 'code',
      'client_id': ApiConfig.xClientId,
      'redirect_uri': ApiConfig.redirectUri,
      'scope': _scopes,
      'state': state,
      'code_challenge': pkce.challenge,
      'code_challenge_method': 'S256',
    });
    final params = await _browser.authorize(url, state: state);
    final token =
        await _api.postForm(Uri.https('api.x.com', '/2/oauth2/token'), {
              'grant_type': 'authorization_code',
              'code': params['code'] ?? '',
              'client_id': ApiConfig.xClientId,
              'redirect_uri': ApiConfig.redirectUri,
              'code_verifier': pkce.verifier,
            })
            as Map<String, dynamic>;
    return _account(
      token['access_token'] as String,
      refreshToken: token['refresh_token'] as String?,
      expiresIn: token['expires_in'] as int?,
    );
  }

  @override
  Future<SocialAccount> connectManually(ManualCredentials c) => _account(c.accessToken!.trim());

  Future<SocialAccount> _account(String token, {String? refreshToken, int? expiresIn}) async {
    final body =
        await _api.getJson(
              Uri.https('api.x.com', '/2/users/me', {'user.fields': 'profile_image_url'}),
              headers: {'Authorization': 'Bearer $token'},
            )
            as Map<String, dynamic>;
    final me = body['data'] as Map<String, dynamic>;
    final id = me['id'] as String;
    return SocialAccount(
      id: SocialAccount.makeId(platform, id),
      platform: platform,
      handle: '@${me['username']}',
      displayName: me['name'] as String,
      avatarUrl: me['profile_image_url'] as String?,
      accessToken: token,
      refreshToken: refreshToken,
      tokenExpiresAt: expiresIn == null ? null : DateTime.now().add(Duration(seconds: expiresIn)),
      platformUserId: id,
      connectedAt: DateTime.now(),
    );
  }

  Future<SocialAccount?> _refresh(SocialAccount account) async {
    final refresh = account.refreshToken;
    if (refresh == null || ApiConfig.xClientId.isEmpty) return null;
    final token =
        await _api.postForm(Uri.https('api.x.com', '/2/oauth2/token'), {
              'grant_type': 'refresh_token',
              'refresh_token': refresh,
              'client_id': ApiConfig.xClientId,
            })
            as Map<String, dynamic>;
    return account.copyWith(
      accessToken: token['access_token'] as String,
      refreshToken: token['refresh_token'] as String?,
      tokenExpiresAt: DateTime.now().add(Duration(seconds: token['expires_in'] as int? ?? 7200)),
    );
  }

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    var current = account;
    SocialAccount? updated;
    final expires = current.tokenExpiresAt;
    if (expires != null && expires.isBefore(DateTime.now().add(const Duration(minutes: 1)))) {
      updated = await _refresh(current);
      current = updated ?? current;
    }

    final Map<String, dynamic> body;
    try {
      body = await _timeline(current, limit);
    } on ApiException catch (e) {
      if (!e.needsReconnect || updated != null) rethrow;
      updated = await _refresh(current);
      if (updated == null) rethrow;
      return FeedResult(_parse(await _timeline(updated, limit), updated), updatedAccount: updated);
    }
    return FeedResult(_parse(body, current), updatedAccount: updated);
  }

  Future<Map<String, dynamic>> _timeline(SocialAccount a, int limit) async {
    final uri = Uri.https('api.x.com', '/2/users/${a.platformUserId}/timelines/reverse_chronological', {
      'max_results': '${limit.clamp(5, 100)}',
      'tweet.fields': 'created_at,public_metrics,attachments,author_id',
      'expansions': 'author_id,attachments.media_keys',
      'user.fields': 'name,username,profile_image_url',
      'media.fields': 'url,preview_image_url,type',
    });
    return await _api.getJson(uri, headers: {'Authorization': 'Bearer ${a.accessToken}'})
        as Map<String, dynamic>;
  }

  List<Post> _parse(Map<String, dynamic> body, SocialAccount account) {
    final includes = body['includes'] as Map<String, dynamic>? ?? const {};
    final users = {
      for (final u in (includes['users'] as List? ?? const []).cast<Map<String, dynamic>>())
        u['id'] as String: u,
    };
    final media = {
      for (final m in (includes['media'] as List? ?? const []).cast<Map<String, dynamic>>())
        m['media_key'] as String: m,
    };

    return [
      for (final t in (body['data'] as List? ?? const []).cast<Map<String, dynamic>>())
        () {
          final author = users[t['author_id']] ?? const {};
          final metrics = t['public_metrics'] as Map<String, dynamic>? ?? const {};
          final keys = (t['attachments']?['media_keys'] as List? ?? const []).cast<String>();
          final username = author['username'] as String? ?? 'unknown';
          return Post(
            id: t['id'] as String,
            platform: platform,
            accountId: account.id,
            authorName: author['name'] as String? ?? username,
            authorHandle: '@$username',
            authorAvatarUrl: author['profile_image_url'] as String?,
            text: t['text'] as String? ?? '',
            media: [
              for (final k in keys)
                if (media[k] case final m?)
                  if ((m['url'] ?? m['preview_image_url']) != null)
                    PostMedia(
                      url: (m['url'] ?? m['preview_image_url']) as String,
                      type: m['type'] == 'photo' ? MediaType.image : MediaType.video,
                      previewUrl: m['preview_image_url'] as String?,
                    ),
            ],
            createdAt: DateTime.parse(t['created_at'] as String),
            permalink: 'https://x.com/$username/status/${t['id']}',
            likeCount: metrics['like_count'] as int?,
            commentCount: metrics['reply_count'] as int?,
            shareCount: metrics['retweet_count'] as int?,
          );
        }(),
    ];
  }
}
