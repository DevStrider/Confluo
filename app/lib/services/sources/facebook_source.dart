import '../../core/config/api_config.dart';
import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../api_client.dart';
import '../oauth/oauth_browser.dart';
import 'social_source.dart';

/// Facebook via the Graph API.
///
/// Meta does not expose the News Feed. With `user_posts` we can read the
/// user's own timeline posts (`/me/posts`), which is what this source shows.
class FacebookSource implements SocialSource {
  FacebookSource(this._api, [this._browser = const OAuthBrowser()]);

  final ApiClient _api;
  final OAuthBrowser _browser;

  static const _scopes = 'public_profile,user_posts';

  Uri _graph(String path, Map<String, String> query) =>
      Uri.https('graph.facebook.com', '/${ApiConfig.graphApiVersion}/$path', query);

  @override
  SocialPlatform get platform => SocialPlatform.facebook;

  @override
  bool get oauthAvailable => ApiConfig.metaAppId.isNotEmpty;

  @override
  String get oauthHint => 'Set META_APP_ID in config.json to enable Facebook Login.';

  @override
  List<CredentialField> get manualFields => const [CredentialField.accessToken];

  @override
  String get manualHelp =>
      'Create a User access token with the user_posts permission in the Graph API Explorer '
      '(developers.facebook.com/tools/explorer) and paste it here.';

  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) async {
    final state = randomString(24);
    final url = Uri.https('www.facebook.com', '/${ApiConfig.graphApiVersion}/dialog/oauth', {
      'client_id': ApiConfig.metaAppId,
      'redirect_uri': ApiConfig.redirectUri,
      'response_type': 'token',
      'scope': _scopes,
      'state': state,
    });
    final params = await _browser.authorize(url, state: state);
    final token = params['access_token'];
    if (token == null) throw const OAuthException('Facebook did not return a token.');
    final expiresIn = int.tryParse(params['expires_in'] ?? '');
    return _account(token, expiresIn: expiresIn);
  }

  @override
  Future<SocialAccount> connectManually(ManualCredentials c) => _account(c.accessToken!.trim());

  Future<SocialAccount> _account(String token, {int? expiresIn}) async {
    final me =
        await _api.getJson(_graph('me', {'fields': 'id,name,picture.type(large)', 'access_token': token}))
            as Map<String, dynamic>;
    final id = me['id'] as String;
    return SocialAccount(
      id: SocialAccount.makeId(platform, id),
      platform: platform,
      handle: me['name'] as String,
      displayName: me['name'] as String,
      avatarUrl: (me['picture']?['data']?['url']) as String?,
      accessToken: token,
      tokenExpiresAt: expiresIn == null ? null : DateTime.now().add(Duration(seconds: expiresIn)),
      platformUserId: id,
      connectedAt: DateTime.now(),
    );
  }

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    final body =
        await _api.getJson(
              _graph('me/posts', {
                'fields':
                    'id,message,story,created_time,full_picture,permalink_url,from,'
                    'reactions.summary(total_count).limit(0),comments.summary(total_count).limit(0),shares',
                'limit': '$limit',
                'access_token': account.accessToken ?? '',
              }),
            )
            as Map<String, dynamic>;

    final posts = [
      for (final p in (body['data'] as List).cast<Map<String, dynamic>>())
        Post(
          id: p['id'] as String,
          platform: platform,
          accountId: account.id,
          authorName: p['from']?['name'] as String? ?? account.displayName,
          authorHandle: p['from']?['name'] as String? ?? account.handle,
          authorAvatarUrl: account.avatarUrl,
          text: (p['message'] ?? p['story'] ?? '') as String,
          media: [if (p['full_picture'] != null) PostMedia(url: p['full_picture'] as String)],
          createdAt: DateTime.parse(p['created_time'] as String),
          permalink: p['permalink_url'] as String?,
          likeCount: p['reactions']?['summary']?['total_count'] as int?,
          commentCount: p['comments']?['summary']?['total_count'] as int?,
          shareCount: p['shares']?['count'] as int?,
        ),
    ];
    return FeedResult(posts);
  }
}
