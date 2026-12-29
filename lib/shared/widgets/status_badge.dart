import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

enum BadgeTone { emerald, amber, rose, sky, neutral }

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final BadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = switch (tone) {
      BadgeTone.emerald => (
          isDark ? PayBackColors.emeraldSoftDark : PayBackColors.emeraldSoftLight,
          isDark ? const Color(0xFF6EE7B7) : PayBackColors.emeraldDeep,
        ),
      BadgeTone.amber => (
          isDark ? PayBackColors.amberSoftDark : PayBackColors.amberSoftLight,
          isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
        ),
      BadgeTone.rose => (
          isDark ? PayBackColors.roseSoftDark : PayBackColors.roseSoftLight,
          isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C),
        ),
      BadgeTone.sky => (
          isDark ? PayBackColors.skySoftDark : PayBackColors.skySoftLight,
          isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
        ),
      BadgeTone.neutral => (
          Theme.of(context).colorScheme.surfaceContainerHighest,
          Theme.of(context).textTheme.bodySmall?.color ?? Colors.grey,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
