import 'dart:io';

import 'package:flutter/foundation.dart';

/// Lets a real phone log in when the server runs on a computer on the same
/// Wi-Fi.
///
/// After a login, Twitch and Tumblr send the browser to
/// `http://localhost:3000/auth/...`. On a phone, that is the phone itself. So
/// while the login page is open, the app listens there and passes everything
/// on to the computer, like `adb reverse` does for the Android emulator.
class LoginTunnel {
  LoginTunnel._(this._socket, this.url);

  final ServerSocket _socket;

  /// The login page's address, through the tunnel.
  final Uri url;

  /// Returns null when [loginPage] needs no tunnel (the server is on
  /// localhost or has a public https address) or [port] is already in use.
  static Future<LoginTunnel?> open(Uri loginPage, {int port = 3000}) async {
    const local = {'localhost', '127.0.0.1', '::1'};
    if (loginPage.scheme != 'http' || local.contains(loginPage.host)) return null;

    final ServerSocket socket;
    try {
      socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException catch (e) {
      debugPrint('No login tunnel: $e');
      return null;
    }
    socket.listen((browser) => _passOn(browser, loginPage.host, loginPage.port));
    return LoginTunnel._(socket, loginPage.replace(host: 'localhost', port: socket.port));
  }

  static Future<void> _passOn(Socket browser, String host, int port) async {
    final Socket server;
    try {
      server = await Socket.connect(host, port, timeout: const Duration(seconds: 10));
    } on SocketException {
      browser.destroy();
      return;
    }
    // A dropped connection shows up in the browser; nothing to handle here.
    browser.cast<List<int>>().pipe(server).ignore();
    server.cast<List<int>>().pipe(browser).ignore();
  }

  Future<void> close() => _socket.close();
}
