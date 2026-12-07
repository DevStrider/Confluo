import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../../core/config/api_config.dart';
import '../../widgets/common.dart';

/// Whether [url] is Twitch's player, which [TwitchEmbedScreen] can show.
bool isTwitchPlayer(String url) =>
    const {'player.twitch.tv', 'clips.twitch.tv'}.contains(Uri.tryParse(url)?.host);

/// A page with nothing but the player. Twitch only plays inside a web page
/// whose domain is given as `parent`.
String twitchPlayerHtml(String embedUrl, {required String parent}) {
  final uri = Uri.parse(embedUrl);
  final src = uri.replace(queryParameters: {...uri.queryParameters, 'parent': parent, 'autoplay': 'true'});
  return '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>html, body, iframe { margin: 0; width: 100%; height: 100%; border: 0; background: #000; overflow: hidden }</style>
</head>
<body><iframe src="${const HtmlEscape(HtmlEscapeMode.attribute).convert('$src')}" allow="autoplay; fullscreen" allowfullscreen></iframe></body>
</html>''';
}

/// Plays a Twitch VOD or clip in Twitch's own player.
class TwitchEmbedScreen extends StatefulWidget {
  const TwitchEmbedScreen({super.key, required this.embedUrl, required this.fallbackUrl});

  final String embedUrl;

  /// The video's page on Twitch, for when the player refuses.
  final String? fallbackUrl;

  @override
  State<TwitchEmbedScreen> createState() => _TwitchEmbedScreenState();
}

class _TwitchEmbedScreenState extends State<TwitchEmbedScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    // iOS would otherwise force fullscreen and wait for a second tap.
    final params =
        WebViewPlatform.instance is WebKitWebViewPlatform
            ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
              mediaTypesRequiringUserAction: const {},
            )
            : const PlatformWebViewControllerCreationParams();
    const parent = ApiConfig.twitchEmbedParent;
    _controller =
        WebViewController.fromPlatformCreationParams(params)
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: (request) {
                // Links in the player (channel name, "watch on Twitch") leave
                // the app instead of replacing the player.
                final uri = Uri.tryParse(request.url);
                final isOurPage = uri?.scheme == 'about' || uri?.host == parent;
                if (!request.isMainFrame || isOurPage) return NavigationDecision.navigate;
                if (mounted) openUrl(context, request.url);
                return NavigationDecision.prevent;
              },
              onWebResourceError: (error) {
                if (error.isForMainFrame ?? false) _openFallback();
              },
            ),
          )
          ..loadHtmlString(twitchPlayerHtml(widget.embedUrl, parent: parent), baseUrl: 'https://$parent');
  }

  void _openFallback() {
    final url = widget.fallbackUrl;
    if (!mounted || url == null) return;
    openUrl(context, url);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          if (widget.fallbackUrl != null)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open on Twitch'),
              onPressed: _openFallback,
            ),
        ],
      ),
      body: SafeArea(child: WebViewWidget(controller: _controller)),
    );
  }
}
