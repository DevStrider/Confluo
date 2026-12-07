import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../models/social_platform.dart';

/// Round avatar from a URL, falling back to coloured initials.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.url, this.size = 42, this.color});

  final String name;
  final String? url;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final initials =
        name
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w.characters.first.toUpperCase())
            .join();
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: color ?? AppColors.foam,
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: color == null ? AppColors.deepSea : AppColors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
    if (url == null || url!.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

/// The platform's own logo in its brand colour.
class PlatformLogo extends StatelessWidget {
  const PlatformLogo(this.platform, {super.key, this.size = 16});

  final SocialPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/logos/${platform.name}.svg',
    width: size,
    height: size,
    semanticsLabel: platform.label,
    colorFilter: ColorFilter.mode(platform.brandColor, BlendMode.srcIn),
  );
}

/// Small pill showing which network a post or account belongs to.
class PlatformBadge extends StatelessWidget {
  const PlatformBadge(this.platform, {super.key, this.showLabel = false});

  final SocialPlatform platform;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: platform.brandColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PlatformLogo(platform, size: showLabel ? 12 : 16),
          if (showLabel) ...[
            const SizedBox(width: 4),
            Text(
              platform.label,
              style: TextStyle(
                color: platform.brandColor,
                fontWeight: FontWeight.w800,
                fontSize: 11,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Friendly empty / error placeholder with one of the crew icons.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  final CrewIcons icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: const BoxDecoration(color: AppColors.foam, shape: BoxShape.circle),
            child: CrewIcon(icon, size: 48, color: AppColors.sea),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate)),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

String timeAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inSeconds < 60) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return DateFormat.MMMd().format(t.toLocal());
}

/// Small print such as "@luffy · Clip · 5h". Leaves the handle out when it
/// only repeats the name, as with posts from the server.
String detailLine(String name, String handle, List<String?> details) =>
    [if (handle.toLowerCase() != name.toLowerCase()) handle, ...details.nonNulls].join(' · ');

String compactCount(int n) => NumberFormat.compact().format(n);

void showSnack(BuildContext context, String message, {CrewIcons? icon}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (icon != null) ...[
              CrewIcon(icon, size: 22, color: AppColors.ninjaOrange),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

Future<void> openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showSnack(context, 'Could not open the link.');
}
