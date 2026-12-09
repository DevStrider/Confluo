import 'dart:io';

import 'package:confluo/services/login_tunnel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Real connections: flutter_test would answer every request with a 400.
  setUp(() => HttpOverrides.global = null);

  Future<HttpClientResponse> get(Uri url) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(url);
    request.followRedirects = false;
    return request.close();
  }

  test('no tunnel when the server is on localhost or uses https', () async {
    for (final url in [
      'http://localhost:3000/auth/twitch/start',
      'http://127.0.0.1:3000/auth/twitch/start',
      'https://confluo.example/auth/twitch/start',
    ]) {
      expect(await LoginTunnel.open(Uri.parse(url), port: 0), isNull, reason: url);
    }
  });

  test('localhost reaches the server until the tunnel closes', () async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <Uri>[];
    server.listen((req) {
      seen.add(req.uri);
      req.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', 'confluo://auth?status=ok')
        ..close();
    });

    // 0.0.0.0 stands in for the Mac's address: it isn't a localhost name.
    final start = Uri.parse('http://0.0.0.0:${server.port}/auth/twitch/start?session=abc');
    final tunnel = (await LoginTunnel.open(start, port: 0))!;
    expect(tunnel.url.host, 'localhost');
    expect(tunnel.url.port, isNot(server.port));

    await get(tunnel.url);
    final callback = await get(
      tunnel.url.replace(path: '/auth/twitch/callback', query: 'code=a%2Bb&state=s'),
    );
    expect(callback.headers.value('location'), 'confluo://auth?status=ok');
    expect(seen.map((u) => '$u'), [
      '/auth/twitch/start?session=abc',
      '/auth/twitch/callback?code=a%2Bb&state=s',
    ]);

    await tunnel.close();
    await expectLater(get(tunnel.url), throwsA(isA<SocketException>()));
  });

  test('an unreachable server ends the request instead of hanging', () async {
    final unused = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final port = unused.port;
    await unused.close();
    final tunnel = (await LoginTunnel.open(Uri.parse('http://0.0.0.0:$port/'), port: 0))!;
    addTearDown(tunnel.close);
    await expectLater(get(tunnel.url), throwsA(isA<IOException>()));
  });

  test('a port in use means no tunnel, not a crash', () async {
    final other = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(other.close);
    expect(await LoginTunnel.open(Uri.parse('http://mac.local:3000/'), port: other.port), isNull);
  });
}
