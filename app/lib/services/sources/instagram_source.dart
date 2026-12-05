import '../../core/config/api_config.dart';
import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../api_client.dart';
import '../oauth/oauth_browser.dart';
import 'social_source.dart';

/// Instagram via the "Instagram API with Instagram Login" (graph.instagram.com).
///
/// Works with Business/Creator accounts and returns the account's own media.
/// Swapping the OAuth code for a token needs the app secret, so in-app login
/// requires a small backend ([ApiConfig.tokenExchangeUrl]). Without one, the
/// user pastes a token generated in the Meta dashboard.
class InstagramSource implements SocialSource {
  InstagramSource(this._api, [this._browser = const OAuthBrowser()]);

  final ApiClient _api;
  final OAuthBrowser _browser;

  @override
  SocialPlatform get platform => SocialPlatform.instagram;

  @override
  bool get oauthAvailable => ApiConfig.instagramAppId.isNotEmpty && ApiConfig.tokenExchangeUrl.isNotEmpty;

  @override
  String get oauthHint =>
      'Instagram login needs INSTAGRAM_APP_ID and a TOKEN_EXCHANGE_URL backend (the app secret '
      'must not ship in the app). Paste a token below instead.';

  @override
  List<CredentialField> get manualFields => const [CredentialField.accessToken];

  @override
  String get manualHelp =>
      'In the Meta dashboard open your app > Instagram > API setup with Instagram login > '
      'Generate access tokens, add your Business/Creator account and paste the token here.';

  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) async {
    final state = randomString(24);
    final url = Uri.https('www.instagram.com', '/oauth/authorize', {
      'client_id': ApiConfig.instagramAppId,
      'redirect_uri': ApiConfig.redirectUri,
      'response_type': 'code',
      'scope': 'instagram_business_basic',
      'state': state,
    });
    final params = await _browser.authorize(url, state: state);
    final code = params['code'];
    if (code == null) throw const OAuthException('Instagram did not return a code.');
    final res =
        await _api.postJson(Uri.parse(ApiConfig.tokenExchangeUrl), {
              'platform': 'instagram',
              'code': code,
              'redirect_uri': ApiConfig.redirectUri,
            })
            as Map<String, dynamic>;
    final expiresIn = res['expires_in'] as int?;
    return _account(res['access_token'] as String, expiresIn: expiresIn);
  }

  @override
  Future<SocialAccount> connectManually(ManualCredentials c) => _account(c.accessToken!.trim());

  Future<SocialAccount> _account(String token, {int? expiresIn}) async {
    final me =
        await _api.getJson(
              Uri.https('graph.instagram.com', '/me', {
                'fields': 'user_id,username,name,profile_picture_url',
                'access_token': token,
              }),
            )
            as Map<String, dynamic>;
    final id = (me['user_id'] ?? me['id']).toString();
    final username = me['username'] as String;
    return SocialAccount(
      id: SocialAccount.makeId(platform, id),
      platform: platform,
      handle: '@$username',
      displayName: me['name'] as String? ?? username,
      avatarUrl: me['profile_picture_url'] as String?,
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
              Uri.https('graph.instagram.com', '/me/media', {
                'fields':
                    'id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,'
                    'username,like_count,comments_count',
                'limit': '$limit',
                'access_token': account.accessToken ?? '',
              }),
            )
            as Map<String, dynamic>;

    final posts = [
      for (final m in (body['data'] as List).cast<Map<String, dynamic>>())
        Post(
          id: m['id'] as String,
          platform: platform,
          accountId: account.id,
          authorName: account.displayName,
          authorHandle: m['username'] != null ? '@${m['username']}' : account.handle,
          authorAvatarUrl: account.avatarUrl,
          text: m['caption'] as String? ?? '',
          media: [
            if (m['media_url'] != null)
              PostMedia(
                url: m['media_url'] as String,
                type: m['media_type'] == 'VIDEO' ? MediaType.video : MediaType.image,
                previewUrl: m['thumbnail_url'] as String?,
              ),
          ],
          createdAt: DateTime.parse(m['timestamp'] as String),
          permalink: m['permalink'] as String?,
          likeCount: m['like_count'] as int?,
          commentCount: m['comments_count'] as int?,
        ),
    ];
    return FeedResult(posts);
  }
}
