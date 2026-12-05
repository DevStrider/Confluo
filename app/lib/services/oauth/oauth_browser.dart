import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../core/config/api_config.dart';

/// PKCE verifier/challenge pair (RFC 7636).
class Pkce {
  Pkce._(this.verifier, this.challenge);

  factory Pkce.generate() {
    final verifier = randomString(64);
    final digest = sha256.convert(ascii.encode(verifier));
    final challenge = base64UrlEncode(digest.bytes).replaceAll('=', '');
    return Pkce._(verifier, challenge);
  }

  final String verifier;
  final String challenge;
}

String randomString(int length) {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final rnd = Random.secure();
  return List.generate(length, (_) => chars[rnd.nextInt(chars.length)]).join();
}

/// Opens the platform's login page in a system browser sheet and returns the
/// parameters the platform appended to the redirect URI.
class OAuthBrowser {
  const OAuthBrowser();

  Future<Map<String, String>> authorize(Uri authorizeUrl, {required String state}) async {
    final result = await FlutterWebAuth2.authenticate(
      url: authorizeUrl.toString(),
      callbackUrlScheme: ApiConfig.redirectScheme,
    );
    final uri = Uri.parse(result);
    // Implicit flows (Facebook) return the token in the fragment.
    final params = <String, String>{
      ...uri.queryParameters,
      if (uri.fragment.isNotEmpty) ...Uri.splitQueryString(uri.fragment),
    };
    if (params['error'] != null) {
      throw OAuthException(params['error_description'] ?? params['error']!);
    }
    if (params['state'] != state) {
      throw const OAuthException('Login response did not match the request (state mismatch).');
    }
    return params;
  }
}

class OAuthException implements Exception {
  const OAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}
