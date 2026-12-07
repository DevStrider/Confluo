import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/post.dart';
import '../widgets/common.dart';
import 'media/media_view.dart';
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
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: post.platform.brandColor, width: 4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostHeader(post: post, onAuthorTap: onAuthorTap),
              if (post.title case final title?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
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
              if (post.isBlank)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    'This post can only be seen on ${post.platform.label}. Tap the arrow to open it.',
                    style: const TextStyle(color: AppColors.slate, fontStyle: FontStyle.italic),
                  ),
                ),
              MediaView(media: post.media, permalink: post.permalink),
              PostMetrics(post: post),
            ],
          ),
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
                          detailLine(post.authorName, post.authorHandle, [
                            switch (post.kind) {
                              'vod' => 'Stream',
                              'clip' => 'Clip',
                              _ => null,
                            },
                            timeAgo(post.createdAt),
                          ]),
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
