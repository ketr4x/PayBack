import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Crisp geometric PayBack logo badge used in the AppBar & Settings brand header.
class PayBackLogo extends StatelessWidget {
  const PayBackLogo({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.30;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF10B981),
            PayBackColors.emerald,
            PayBackColors.emeraldDeep,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: PayBackColors.emerald.withValues(alpha: 0.32),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: -size * 0.15,
            right: -size * 0.15,
            child: Container(
              width: size * 0.65,
              height: size * 0.65,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
          ),
          Icon(
            Icons.swap_horiz_rounded,
            color: Colors.white,
            size: size * 0.62,
          ),
        ],
      ),
    );
  }
}
