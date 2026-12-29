import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

class CollectionProgressBar extends StatelessWidget {
  const CollectionProgressBar({
    super.key,
    required this.progress,
    this.height = 7,
    this.isOverdue = false,
  });

  final double progress;
  final double height;
  final bool isOverdue;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark
        ? PayBackColors.darkSurfaceVariant
        : PayBackColors.lightSurfaceVariant;
    final fillColor = clamped >= 1.0
        ? PayBackColors.emeraldBright
        : isOverdue
            ? PayBackColors.rose
            : (clamped > 0 ? PayBackColors.emerald : PayBackColors.amber);

    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        width: double.infinity,
        color: trackColor,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: clamped),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) {
            return FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value,
              child: Container(
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
