import 'dart:convert';
import 'dart:io';

import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes/memory_store.dart';

const feedJson = '''{"posts":[
  {"id":2,"platform":"twitch","platformPostId":"clip:abc","kind":"clip",
   "author":{"id":"1","name":"SeaChef","avatarUrl":null},"title":"Ramen reveal","text":"Clipped by zoro",
   "postUrl":"https://clips.twitch.tv/abc","createdAt":"2026-12-06T15:00:00.000Z",
   "media":[{"type":"embed","url":"https://clips.twitch.tv/embed?clip=abc","thumbnailUrl":"https://t/1.jpg","width":480,"height":272}]},
  {"id":1,"platform":"tumblr","platformPostId":"771","kind":"text",
   "author":{"id":"t:1","name":"luffy-blog","avatarUrl":null},"title":null,"text":"hi",
   "postUrl":"https://tumblr.com/p/771","createdAt":"2026-12-06T14:00:00.000Z","media":[]}
],"nextBefore":null}''';

BackendClient backend(http.Client client, {MemoryStore? store}) =>
    BackendClient(http: client, baseUrl: 'http://srv:3000', store: store ?? MemoryStore(session: 'tok'));

void main() {
  test('ensureSession creates and stores a token once', () async {
    final calls = <String>[];
    final store = MemoryStore();
    final client = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      return http.Response('{"token":"new"}', 201);
    });
    final b = backend(client, store: store);

    expect(await b.ensureSession(), 'new');
    expect(await b.ensureSession(), 'new');
    expect(calls, ['POST /api/session']);
    expect(store.session, 'new');
  });

  test('ensureSession replaces a token the server rejects', () async {
    final store = MemoryStore(session: 'old');
    final client = MockClient((req) async {
      if (req.url.path == '/api/me') return http.Response('{"error":"Not signed in."}', 401);
      return http.Response('{"token":"fresh"}', 201);
    });

    expect(await backend(client, store: store).ensureSession(), 'fresh');
    expect(store.session, 'fresh');
  });

  test('feed sends bearer token and parses posts', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/me') return http.Response('{"accounts":[]}', 200);
      expect(req.headers['Authorization'], 'Bearer tok');
      expect(req.url.path, '/api/feed');
      expect(req.url.queryParameters['limit'], '300');
      return http.Response(feedJson, 200);
    });

    final posts = await backend(client).feed();
    expect(posts.map((p) => p.key), ['twitch:clip:abc', 'tumblr:771']);
    expect(posts.first.title, 'Ramen reveal');
  });

  test('socket failure → ApiErrorKind.network', () async {
    final client = MockClient((_) => throw const SocketException('down'));
    expect(
      () => backend(client).refresh(),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.network)),
    );
  });

  test('refresh parses inserted, updated and per-platform errors with code', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/me') return http.Response('{"accounts":[]}', 200);
      expect(req.method, 'POST');
      return http.Response(
        jsonEncode({
          'inserted': 0,
          'updated': 5,
          'added': 0,
          'errors': [
            {'platform': 'tumblr', 'code': 'reconnect', 'message': 'Tumblr login expired. Please reconnect.'},
          ],
        }),
        200,
      );
    });

    final r = await backend(client).refresh();
    expect((r.inserted, r.updated, r.added), (0, 5, 0));
    expect(r.errors.single.platform, SocialPlatform.tumblr);
    expect(r.errors.single.code, 'reconnect');
  });

  test('server error body becomes the exception message', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/me') return http.Response('{"accounts":[]}', 200);
      return http.Response('{"error":"Connect at least one account first."}', 400);
    });
    expect(
      () => backend(client).refresh(),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Connect at least one account first.')),
    );
  });

  test('me lists linked accounts and authStartUri carries the session', () async {
    final client = MockClient(
      (req) async => http.Response('{"accounts":[{"platform":"twitch","username":"confluo_crew"}]}', 200),
    );
    final b = backend(client);
    final accounts = await b.me();
    expect(accounts.single.platform, SocialPlatform.twitch);
    expect(accounts.single.username, 'confluo_crew');
    expect(
      b.authStartUri(SocialPlatform.tumblr, 'tok').toString(),
      'http://srv:3000/auth/tumblr/start?session=tok',
    );
  });
}
