import 'package:material_ui/material_ui.dart';

import '../../core/constants/avatar_colors.dart';

class FriendAvatar extends StatelessWidget {
  const FriendAvatar({
    super.key,
    required this.name,
    required this.colorValue,
    this.emoji,
    this.radius = 22,
    this.showBorder = false,
    this.cutoutColor,
  });

  final String name;
  final int colorValue;
  final String? emoji;
  final double radius;
  final bool showBorder;

  /// Optional outer cutout ring color (e.g. card surface color) for clean
  /// Revolut-style overlapping avatar stacks.
  final Color? cutoutColor;

  @override
  Widget build(BuildContext context) {
    final baseColor = avatarColorFromValue(colorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasEmoji = emoji != null && emoji!.trim().isNotEmpty;
    final label = hasEmoji ? emoji!.trim() : initialsFromName(name);

    final inner = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            baseColor.withValues(alpha: isDark ? 0.28 : 0.20),
            baseColor.withValues(alpha: isDark ? 0.16 : 0.11),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: showBorder
              ? baseColor
              : baseColor.withValues(alpha: isDark ? 0.48 : 0.34),
          width: showBorder ? 2 : 1.1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          fontSize: hasEmoji ? radius * 0.90 : radius * 0.72,
          fontWeight: FontWeight.w800,
          color: isDark
              ? Color.lerp(baseColor, Colors.white, 0.25)
              : baseColor,
          height: 1.0,
          letterSpacing: -0.2,
        ),
      ),
    );

    if (cutoutColor == null) return inner;
    return Container(
      padding: const EdgeInsets.all(1.8),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cutoutColor,
      ),
      child: inner,
    );
  }
}
