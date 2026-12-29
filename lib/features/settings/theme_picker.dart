import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

class ThemePicker extends StatelessWidget {
  const ThemePicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final ThemeMode selected;
  final ValueChanged<ThemeMode>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (mode, name) in const [
        (ThemeMode.system, 'System'),
        (ThemeMode.light, 'Light'),
        (ThemeMode.dark, 'Dark'),
      ])
        Expanded(child: _option(context, mode, name)),
    ],
  );

  Widget _option(BuildContext context, ThemeMode mode, String name) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = selected == mode;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onChanged == null
              ? null
              : () {
                  if (!active) onChanged!(mode);
                },
          borderRadius: BorderRadius.circular(15),
          child: Column(
            spacing: 7,
            children: [
              Container(
                height: 82,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border.all(
                    color: active ? scheme.primary : scheme.outline,
                    width: active ? 2 : 1,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _ThemePreview(mode)),
                    if (active)
                      Positioned(
                        right: 3,
                        top: 3,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.primary,
                            border: Border.all(
                              color: scheme.surface,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            color: scheme.onPrimary,
                            size: 16,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: active ? scheme.primary : scheme.onSurface,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A miniature dashboard, split diagonally for the system setting.
class _ThemePreview extends CustomPainter {
  const _ThemePreview(this.mode);
  final ThemeMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint();
    void box(
      double x,
      double y,
      double width,
      double height,
      double radius,
      Color color,
    ) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          Radius.circular(radius),
        ),
        paint..color = color,
      );
    }

    void dashboard(bool dark) {
      final surface = dark ? PayBackColors.darkSurfaceVariant : Colors.white;
      final muted = dark ? const Color(0xFF73879A) : const Color(0xFFB4C4D0);
      final accent = dark
          ? PayBackColors.emeraldBright
          : PayBackColors.emeraldDeep;
      box(
        0,
        0,
        w,
        h,
        11,
        dark ? PayBackColors.darkBg : const Color(0xFFE7EEF3),
      );
      box(9, 9, w * .27, 4, 2, muted);
      box(
        9,
        18,
        w - 18,
        22,
        5,
        dark ? PayBackColors.emeraldForest : PayBackColors.emerald,
      );
      box(15, 24, w * .28, 4, 2, Colors.white);
      box(15, 32, w * .44, 2, 1, Colors.white60);
      for (final y in [45.0, 60.0]) {
        box(9, y, w - 18, 12, 4, surface);
        box(13, y + 3, 6, 6, 3, muted);
        box(22, y + 4.5, w * .21, 3, 1.5, muted);
        box(w * .7, y + 4.5, w * .13, 3, 1.5, accent);
      }
    }

    dashboard(mode == ThemeMode.dark);
    if (mode == ThemeMode.system) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..moveTo(w * .65, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h)
          ..lineTo(w * .35, h)
          ..close(),
      );
      dashboard(true);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ThemePreview oldDelegate) => oldDelegate.mode != mode;
}
