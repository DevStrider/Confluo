import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../models/post.dart';
import '../widgets/common.dart';
import 'post_detail_screen.dart';

class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, this.onAuthorTap});

  final Post post;
  final VoidCallback? onAuthorTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap:
            () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostDetailScreen(post: post))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PostHeader(post: post, onAuthorTap: onAuthorTap),
            if (post.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Text(
                  post.text,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
              ),
            if (post.media.isNotEmpty) PostMediaView(media: post.media.first),
            PostMetrics(post: post),
          ],
        ),
      ),
    );
  }
}

class PostHeader extends StatelessWidget {
  const PostHeader({super.key, required this.post, this.onAuthorTap});

  final Post post;
  final VoidCallback? onAuthorTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
      child: Row(
        children: [
          GestureDetector(
            onTap: onAuthorTap,
            child: Avatar(name: post.authorName, url: post.authorAvatarUrl),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: onAuthorTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.authorName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${post.authorHandle} · ${timeAgo(post.createdAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.slate, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          PlatformBadge(post.platform),
          if (post.permalink != null)
            IconButton(
              tooltip: 'Open on ${post.platform.label}',
              icon: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.slate),
              onPressed: () => openUrl(context, post.permalink!),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class PostMediaView extends StatelessWidget {
  const PostMediaView({super.key, required this.media, this.aspectRatio = 16 / 10});

  final PostMedia media;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            media.displayUrl,
            fit: BoxFit.cover,
            loadingBuilder:
                (_, child, progress) => progress == null ? child : const ColoredBox(color: AppColors.foam),
            errorBuilder:
                (_, __, ___) => const ColoredBox(
                  color: AppColors.foam,
                  child: Icon(Icons.image_not_supported_outlined, color: AppColors.shallows),
                ),
          ),
          if (media.type != MediaType.image)
            const Center(
              child: CircleAvatar(
                radius: 26,
                backgroundColor: Color(0x99083B6B),
                child: Icon(Icons.play_arrow_rounded, color: AppColors.white, size: 34),
              ),
            ),
        ],
      ),
    );
  }
}

/// Likes, comments and shares; nothing when the platform gave no counts.
class PostMetrics extends StatelessWidget {
  const PostMetrics({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    if (post.likeCount == null && post.commentCount == null && post.shareCount == null) {
      return const SizedBox.shrink();
    }

    Widget metric(IconData icon, int? n) => Padding(
      padding: const EdgeInsets.only(right: 18),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.slate),
          const SizedBox(width: 5),
          Text(
            n == null ? '-' : compactCount(n),
            style: const TextStyle(color: AppColors.slate, fontSize: 13),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.divider))),
      child: Row(
        children: [
          metric(Icons.favorite_border_rounded, post.likeCount),
          metric(Icons.chat_bubble_outline_rounded, post.commentCount),
          metric(Icons.repeat_rounded, post.shareCount),
        ],
      ),
    );
  }
}

Future<void> openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showSnack(context, 'Could not open the link.');
}
