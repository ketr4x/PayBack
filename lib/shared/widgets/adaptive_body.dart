import 'package:material_ui/material_ui.dart';

/// Centers page content cleanly on wide/unfolded screens (e.g. Z Fold7 inner
/// display or tablets) while remaining full-width on standard phone screens.
class AdaptivePageBody extends StatelessWidget {
  const AdaptivePageBody({
    super.key,
    required this.child,
    this.maxWidth = 720,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
