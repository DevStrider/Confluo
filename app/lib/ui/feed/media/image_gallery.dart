import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Swipeable pages with a "1/4" counter and dots, for posts with several
/// photos (or photos and videos).
class ImageGallery extends StatefulWidget {
  const ImageGallery({super.key, required this.children});

  final List<Widget> children;

  @override
  State<ImageGallery> createState() => _ImageGalleryState();
}

class _ImageGalleryState extends State<ImageGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final count = widget.children.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView(onPageChanged: (i) => setState(() => _page = i), children: widget.children),
        Positioned(
          top: 10,
          right: 10,
          // A swipe that starts here belongs to the photos too.
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0x99083B6B),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_page + 1}/$count',
                style: const TextStyle(color: AppColors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 14,
          child: IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page ? AppColors.ninjaOrange : const Color(0xB3FFFFFF),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
