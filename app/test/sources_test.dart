import 'dart:convert';

import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/sources/bluesky_source.dart';
import 'package:confluo/services/sources/mastodon_source.dart';
import 'package:confluo/services/sources/x_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

SocialAccount account(SocialPlatform p, {String? instance, String? userId, String? refresh}) => SocialAccount(
  id: '${p.name}:1',
  platform: p,
  handle: '@me',
  displayName: 'Me',
  accessToken: 'token',
  refreshToken: refresh,
  instanceUrl: instance,
  platformUserId: userId,
  connectedAt: DateTime(2026),
);

ApiClient client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(client: MockClient(handler));

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('Mastodon: parses home timeline, unwraps boosts, strips HTML', () async {
    late http.Request seen;
    final source = MastodonSource(
      client((req) async {
        seen = req;
        return json([
          {
            'id': '10',
            'created_at': '2026-12-04T10:00:00.000Z',
            'reblog': {
              'content': '<p>Hello &amp; welcome</p><p>to the sea</p>',
              'url': 'https://mastodon.social/@zoro/1',
              'favourites_count': 3,
              'replies_count': 1,
              'reblogs_count': 2,
              'media_attachments': [],
              'account': {'acct': 'zoro', 'username': 'zoro', 'display_name': '', 'avatar': 'a.png'},
            },
            'account': {'acct': 'me', 'username': 'me', 'display_name': 'Me'},
          },
        ]);
      }),
    );

    final r = await source.fetchFeed(account(SocialPlatform.mastodon, instance: 'https://mastodon.social'));
    expect(seen.url.path, '/api/v1/timelines/home');
    expect(seen.headers['Authorization'], 'Bearer token');
    final p = r.posts.single;
    expect(p.authorName, 'zoro');
    expect(p.authorHandle, '@zoro@mastodon.social');
    expect(p.text, 'Hello & welcome\n\nto the sea');
    expect(p.likeCount, 3);
  });

  test('X: joins tweets with included users and media', () async {
    final source = XSource(
      client((req) async {
        expect(req.url.path, '/2/users/42/timelines/reverse_chronological');
        return json({
          'data': [
            {
              'id': '1',
              'text': 'Set sail',
              'author_id': '7',
              'created_at': '2026-12-04T10:00:00.000Z',
              'public_metrics': {'like_count': 5, 'reply_count': 1, 'retweet_count': 2},
              'attachments': {
                'media_keys': ['m1'],
              },
            },
          ],
          'includes': {
            'users': [
              {'id': '7', 'name': 'Captain', 'username': 'captain', 'profile_image_url': 'p.png'},
            ],
            'media': [
              {'media_key': 'm1', 'type': 'photo', 'url': 'https://pbs.twimg.com/x.jpg'},
            ],
          },
        });
      }),
    );

    final r = await source.fetchFeed(account(SocialPlatform.x, userId: '42'));
    final p = r.posts.single;
    expect(p.authorHandle, '@captain');
    expect(p.media.single.url, 'https://pbs.twimg.com/x.jpg');
    expect(p.permalink, 'https://x.com/captain/status/1');
    expect(p.shareCount, 2);
  });

  test('Bluesky: refreshes an expired session and retries once', () async {
    var timelineCalls = 0;
    final source = BlueskySource(
      client((req) async {
        if (req.url.path.endsWith('refreshSession')) {
          expect(req.headers['Authorization'], 'Bearer refresh');
          return json({'accessJwt': 'new-access', 'refreshJwt': 'new-refresh'});
        }
        timelineCalls++;
        if (req.headers['Authorization'] == 'Bearer token') {
          return json({'error': 'ExpiredToken', 'message': 'Token has expired'}, 400);
        }
        return json({
          'feed': [
            {
              'post': {
                'uri': 'at://did:plc:1/app.bsky.feed.post/abc',
                'cid': 'cid1',
                'author': {'handle': 'nami.bsky.social', 'displayName': 'Nami'},
                'record': {'text': 'Clear skies', 'createdAt': '2026-12-04T10:00:00.000Z'},
                'indexedAt': '2026-12-04T10:00:01.000Z',
                'likeCount': 9,
              },
            },
          ],
        });
      }),
    );

    final r = await source.fetchFeed(
      account(SocialPlatform.bluesky, instance: 'https://bsky.social', refresh: 'refresh'),
    );
    expect(timelineCalls, 2);
    expect(r.updatedAccount?.accessToken, 'new-access');
    expect(r.posts.single.permalink, 'https://bsky.app/profile/nami.bsky.social/post/abc');
  });

  test('ApiClient maps status codes to error kinds', () async {
    Future<ApiErrorKind> kindFor(int status) async {
      try {
        await client(
          (_) async => json({
            'error': {'message': 'nope'},
          }, status),
        ).getJson(Uri.parse('https://x.test'));
      } on ApiException catch (e) {
        return e.kind;
      }
      throw StateError('no error');
    }

    expect(await kindFor(401), ApiErrorKind.unauthorized);
    expect(await kindFor(402), ApiErrorKind.paymentRequired);
    expect(await kindFor(429), ApiErrorKind.rateLimited);
    expect(await kindFor(503), ApiErrorKind.server);
  });
}
