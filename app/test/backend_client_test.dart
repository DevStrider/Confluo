import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes/memory_store.dart';

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> feedPost(String id, String createdAt, {String? text}) => {
  'id': 1,
  'platform': 'tumblr',
  'platformPostId': id,
  'kind': 'text',
  'author': {'id': 'b1', 'name': 'luffy-blog', 'avatarUrl': null},
  'title': null,
  'text': text,
  'postUrl': 'https://tumblr.com/p/$id',
  'createdAt': createdAt,
  'media': <Object>[],
};

Matcher throwsApi(ApiErrorKind kind, [String? message]) => throwsA(
  isA<ApiException>()
      .having((e) => e.kind, 'kind', kind)
      .having((e) => e.message, 'message', message ?? anything),
);

void main() {
  late MemoryStore store;
  late List<String> requests;

  setUp(() {
    store = MemoryStore(session: 'tok');
    requests = [];
  });

  BackendClient backend(
    FutureOr<http.Response> Function(http.Request) handler, {
    Duration timeout = const Duration(seconds: 15),
  }) => BackendClient(
    http: MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      return handler(req);
    }),
    baseUrl: 'http://server.test:3000',
    store: store,
    timeout: timeout,
  );

  group('session', () {
    test('ensureSession creates and stores a token once', () async {
      store.session = null;
      final b = backend(
        (req) =>
            req.url.path == '/api/session' ? json({'token': 'new'}, 201) : json({'accounts': <Object>[]}),
      );
      expect(await b.ensureSession(), 'new');
      expect(store.session, 'new');
      expect(await b.ensureSession(), 'new');
      expect(requests.where((r) => r == 'POST /api/session'), hasLength(1));
    });

    test('two first calls at once share one new session', () async {
      store.session = null;
      var created = 0;
      final b = backend((req) async {
        if (req.url.path == '/api/session') return json({'token': 'new${++created}'}, 201);
        expect(req.headers['Authorization'], 'Bearer new1');
        return json({'accounts': <Object>[]});
      });
      await Future.wait([b.ensureSession(), b.me()]);
      expect(created, 1);
      expect(store.session, 'new1');
    });

    test('ensureSession replaces a token the server rejects', () async {
      final b = backend(
        (req) =>
            req.url.path == '/api/session'
                ? json({'token': 'new'}, 201)
                : json({'error': 'Not signed in.'}, 401),
      );
      expect(await b.ensureSession(), 'new');
      expect(store.session, 'new');
      expect(requests, ['GET /api/me', 'POST /api/session']);
    });

    test('ensureSession keeps the token when the server is down or failing', () async {
      await expectLater(
        backend((_) => json({'error': 'Internal server error'}, 500)).ensureSession(),
        throwsApi(ApiErrorKind.server),
      );
      await expectLater(
        backend((_) => throw const SocketException('down')).ensureSession(),
        throwsApi(ApiErrorKind.network),
      );
      expect(store.session, 'tok', reason: 'a new session would lose the linked accounts');
      expect(requests, isNot(contains('POST /api/session')));
    });
  });

  group('calls', () {
    test('me lists the linked accounts', () async {
      final b = backend((req) {
        expect(req.headers['Authorization'], 'Bearer tok');
        return json({
          'accounts': [
            {'platform': 'twitch', 'username': 'confluo_crew'},
          ],
        });
      });
      final account = (await b.me()).single;
      expect((account.platform, account.username), (SocialPlatform.twitch, 'confluo_crew'));
    });

    test('authStartUri points at the server login page', () {
      expect(
        backend((_) => json({})).authStartUri(SocialPlatform.tumblr, 'a b').toString(),
        'http://server.test:3000/auth/tumblr/start?session=a+b',
      );
    });

    test('disconnect deletes the account and accepts an empty answer', () async {
      await backend((req) {
        expect(req.headers['Authorization'], 'Bearer tok');
        return http.Response('', 204);
      }).disconnect(SocialPlatform.twitch);
      expect(requests, ['DELETE /api/accounts/twitch']);
    });

    test('feed sends bearer token and parses posts', () async {
      final b = backend((req) {
        expect(req.headers['Authorization'], 'Bearer tok');
        expect(req.url.queryParameters['limit'], '300');
        return json({
          'posts': [
            feedPost('2', '2026-12-06T14:00:00.000Z', text: 'Ahoy 🏴‍☠️'),
            feedPost('1', '2026-12-05T14:00:00.000Z'),
          ],
          'nextBefore': null,
        });
      });
      final posts = await b.feed();
      expect(posts.map((p) => p.key), ['tumblr:2', 'tumblr:1']);
      expect(posts.first.text, 'Ahoy 🏴‍☠️');
    });

    test('refresh parses the counts and per-platform errors with code', () async {
      final b = backend(
        (_) => json({
          'inserted': 4,
          'updated': 6,
          'added': 5,
          'errors': [
            {'platform': 'tumblr', 'code': 'reconnect', 'message': 'Tumblr login expired. Please reconnect.'},
          ],
        }),
      );
      final r = await b.refresh();
      expect(requests, ['POST /api/feed/refresh']);
      expect((r.inserted, r.updated, r.added), (4, 6, 5));
      final e = r.errors.single;
      expect(e.platform, SocialPlatform.tumblr);
      expect(e.code, 'reconnect');
      expect(e.message, 'Tumblr login expired. Please reconnect.');
    });
  });

  group('errors', () {
    test('socket failure → network', () {
      for (final error in [const SocketException('down'), http.ClientException('closed')]) {
        expect(
          backend((_) => throw error).refresh(),
          throwsApi(ApiErrorKind.network, 'Confluo server unreachable.'),
        );
      }
    });

    test('no answer in time → timeout', () {
      final b = backend((_) => Completer<http.Response>().future, timeout: const Duration(milliseconds: 10));
      expect(b.feed(), throwsApi(ApiErrorKind.timeout));
    });

    test('a refresh may take longer than other calls', () async {
      // The server waits for Twitch and Tumblr, one slow answer after the other.
      final b = backend((req) async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return json({'inserted': 1, 'updated': 0, 'added': 1, 'errors': <Object>[], 'posts': <Object>[]});
      }, timeout: const Duration(milliseconds: 10));
      expect((await b.refresh()).added, 1);
      await expectLater(b.feed(), throwsApi(ApiErrorKind.timeout));
    });

    test('401 → unauthorized', () {
      expect(
        backend((_) => json({'error': 'Not signed in.'}, 401)).feed(),
        throwsApi(ApiErrorKind.unauthorized, 'Not signed in.'),
      );
    });

    test('other failures → server, with the message from the body if there is one', () {
      expect(
        backend((_) => json({'error': 'Connect at least one account first.'}, 400)).refresh(),
        throwsApi(ApiErrorKind.server, 'Connect at least one account first.'),
      );
      expect(
        backend((_) => http.Response('<html>Bad gateway</html>', 502)).refresh(),
        throwsApi(ApiErrorKind.server, 'Confluo server error (HTTP 502).'),
      );
    });

    test('an answer that is not ours → badResponse', () {
      for (final body in ['<html>hello</html>', '{"posts":[{}]}', '']) {
        expect(backend((_) => http.Response(body, 200)).feed(), throwsApi(ApiErrorKind.badResponse));
      }
    });
  });
}
