import '../../core/config/api_config.dart';
import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../api_client.dart';
import 'social_source.dart';

/// Bluesky via the AT Protocol XRPC API. Free; logs in with an app password.
class BlueskySource implements SocialSource {
  BlueskySource(this._api);

  final ApiClient _api;

  @override
  SocialPlatform get platform => SocialPlatform.bluesky;

  @override
  bool get oauthAvailable => false;

  @override
  String get oauthHint => 'Bluesky uses app passwords, which are simpler for a client app.';

  @override
  List<CredentialField> get manualFields => const [CredentialField.identifier, CredentialField.appPassword];

  @override
  String get manualHelp =>
      'In Bluesky open Settings > Privacy and security > App passwords, create one and enter '
      'it with your handle (e.g. name.bsky.social). Never use your main password.';

  Uri _xrpc(String service, String method, [Map<String, String>? q]) =>
      Uri.parse('$service/xrpc/$method').replace(queryParameters: q);

  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) => throw UnsupportedError(oauthHint);

  @override
  Future<SocialAccount> connectManually(ManualCredentials c) async {
    final service = ApiConfig.blueskyService;
    final session =
        await _api.postJson(_xrpc(service, 'com.atproto.server.createSession'), {
              'identifier': c.identifier!.trim().replaceFirst('@', ''),
              'password': c.password!.trim(),
            })
            as Map<String, dynamic>;
    final did = session['did'] as String;
    final access = session['accessJwt'] as String;

    final profile =
        await _api.getJson(
              _xrpc(service, 'app.bsky.actor.getProfile', {'actor': did}),
              headers: {'Authorization': 'Bearer $access'},
            )
            as Map<String, dynamic>;

    return SocialAccount(
      id: SocialAccount.makeId(platform, did),
      platform: platform,
      handle: '@${session['handle']}',
      displayName:
          (profile['displayName'] as String?)?.isNotEmpty == true
              ? profile['displayName'] as String
              : session['handle'] as String,
      avatarUrl: profile['avatar'] as String?,
      accessToken: access,
      refreshToken: session['refreshJwt'] as String,
      instanceUrl: service,
      platformUserId: did,
      connectedAt: DateTime.now(),
    );
  }

  Future<SocialAccount> _refresh(SocialAccount a) async {
    final s =
        await _api.postJson(
              _xrpc(a.instanceUrl ?? ApiConfig.blueskyService, 'com.atproto.server.refreshSession'),
              const {},
              headers: {'Authorization': 'Bearer ${a.refreshToken}'},
            )
            as Map<String, dynamic>;
    return a.copyWith(accessToken: s['accessJwt'] as String, refreshToken: s['refreshJwt'] as String);
  }

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    try {
      return FeedResult(await _timeline(account, limit));
    } on ApiException catch (e) {
      // Access JWTs live ~2 hours; Bluesky answers 400 ExpiredToken or 401.
      final expired = e.needsReconnect || e.message.contains('xpired');
      if (!expired || account.refreshToken == null) rethrow;
      final updated = await _refresh(account);
      return FeedResult(await _timeline(updated, limit), updatedAccount: updated);
    }
  }

  Future<List<Post>> _timeline(SocialAccount a, int limit) async {
    final body =
        await _api.getJson(
              _xrpc(a.instanceUrl ?? ApiConfig.blueskyService, 'app.bsky.feed.getTimeline', {
                'limit': '${limit.clamp(1, 100)}',
              }),
              headers: {'Authorization': 'Bearer ${a.accessToken}'},
            )
            as Map<String, dynamic>;

    return [
      for (final item in (body['feed'] as List).cast<Map<String, dynamic>>())
        () {
          final p = item['post'] as Map<String, dynamic>;
          final author = p['author'] as Map<String, dynamic>;
          final record = p['record'] as Map<String, dynamic>;
          final handle = author['handle'] as String;
          final rkey = (p['uri'] as String).split('/').last;
          return Post(
            id: p['cid'] as String,
            platform: platform,
            accountId: a.id,
            authorName:
                (author['displayName'] as String?)?.isNotEmpty == true
                    ? author['displayName'] as String
                    : handle,
            authorHandle: '@$handle',
            authorAvatarUrl: author['avatar'] as String?,
            text: record['text'] as String? ?? '',
            media: _images(p['embed']),
            createdAt: DateTime.parse((p['indexedAt'] ?? record['createdAt']) as String),
            permalink: 'https://bsky.app/profile/$handle/post/$rkey',
            likeCount: p['likeCount'] as int?,
            commentCount: p['replyCount'] as int?,
            shareCount: p['repostCount'] as int?,
          );
        }(),
    ];
  }

  static List<PostMedia> _images(Object? embed) {
    if (embed is! Map<String, dynamic>) return const [];
    final images = embed['images'] ?? embed['media']?['images'];
    if (images is List) {
      return [
        for (final i in images.cast<Map<String, dynamic>>())
          PostMedia(url: i['fullsize'] as String, previewUrl: i['thumb'] as String?),
      ];
    }
    if (embed['thumbnail'] is String) {
      return [PostMedia(url: embed['thumbnail'] as String, type: MediaType.video)];
    }
    return const [];
  }
}
