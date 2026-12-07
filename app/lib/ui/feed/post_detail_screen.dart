import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/post.dart';
import '../../state/feed_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import 'media/media_view.dart';
import 'post_card.dart';

class PostDetailScreen extends StatelessWidget {
  const PostDetailScreen({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Post'),
            const SizedBox(width: 10),
            PlatformBadge(post.platform, showLabel: true),
          ],
        ),
      ),
      body: ListView(
        children: [
          Container(
            color: AppColors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostHeader(post: post),
                if (post.title != null && post.title!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Text(
                      post.title!,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.3),
                    ),
                  ),
                if (post.text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: SelectableText(post.text, style: const TextStyle(fontSize: 17, height: 1.4)),
                  ),
                MediaView(media: post.media, permalink: post.permalink, title: post.title),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Text(
                    DateFormat.yMMMMEEEEd().add_jm().format(post.createdAt.toLocal()),
                    style: const TextStyle(color: AppColors.slate),
                  ),
                ),
                if (post.hasMetrics) PostMetrics(post: post),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (post.permalink != null)
                  FilledButton.icon(
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text('Open on ${post.platform.label}'),
                    onPressed: () => openUrl(context, post.permalink!),
                  ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.person_search_rounded),
                  label: Text('Only show posts by ${post.authorName}'),
                  onPressed: () {
                    context.read<FeedController>().showOnlyAuthor(post.authorKey);
                    context.read<HomeTabs>().value = HomeTabs.feed;
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
