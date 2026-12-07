import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/config/api_config.dart';
import '../../widgets/common.dart';

/// Plays a Twitch VOD or clip in Twitch's own embedded player. Twitch only
/// allows the embed on a page whose host is listed as `parent`.
class TwitchEmbedScreen extends StatefulWidget {
  const TwitchEmbedScreen({super.key, required this.embedUrl, this.fallbackUrl, this.title});

  final String embedUrl;

  /// Opened in the browser if the player can't load.
  final String? fallbackUrl;
  final String? title;

  static bool canPlay(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host == 'player.twitch.tv' || host == 'clips.twitch.tv';
  }

  /// The embed URL with the `parent` and `autoplay` parameters Twitch needs.
  static String playerUrl(String embedUrl) {
    final uri = Uri.parse(embedUrl);
    return uri
        .replace(
          queryParameters: {
            ...uri.queryParameters,
            'parent': ApiConfig.twitchEmbedParent,
            'autoplay': 'true',
          },
        )
        .toString();
  }

  @override
  State<TwitchEmbedScreen> createState() => _TwitchEmbedScreenState();
}

class _TwitchEmbedScreenState extends State<TwitchEmbedScreen> {
  late final WebViewController _web;
  bool _fellBack = false;

  @override
  void initState() {
    super.initState();
    final src = const HtmlEscape(
      HtmlEscapeMode.attribute,
    ).convert(TwitchEmbedScreen.playerUrl(widget.embedUrl));
    _web =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..setNavigationDelegate(NavigationDelegate(onWebResourceError: _onError))
          ..loadHtmlString(
            '<html><head><meta name="viewport" content="width=device-width,initial-scale=1"></head>'
            '<body style="margin:0;background:#000">'
            '<iframe src="$src" width="100%" height="100%" frameborder="0" allowfullscreen '
            'allow="autoplay; fullscreen"></iframe></body></html>',
            baseUrl: 'https://${ApiConfig.twitchEmbedParent}',
          );
  }

  void _onError(WebResourceError e) {
    if (e.isForMainFrame != true || _fellBack || !mounted) return;
    _fellBack = true;
    final url = widget.fallbackUrl;
    Navigator.of(context).pop();
    if (url != null) openUrl(context, url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title ?? 'Twitch', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.fallbackUrl != null)
            IconButton(
              tooltip: 'Open on Twitch',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => openUrl(context, widget.fallbackUrl!),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(child: AspectRatio(aspectRatio: 16 / 9, child: WebViewWidget(controller: _web))),
      ),
    );
  }
}
