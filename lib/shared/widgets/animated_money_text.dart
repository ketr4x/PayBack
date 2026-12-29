import 'package:material_ui/material_ui.dart';

import '../../core/constants/currencies.dart';
import '../../core/utils/money_formatter.dart';

/// Smoothly animates integer minor-unit currency changes for hero balances.
class AnimatedMoneyText extends StatelessWidget {
  const AnimatedMoneyText(
    this.minorUnits, {
    super.key,
    required this.currency,
    this.style,
    this.showSign = false,
    this.compactZeroDecimals = false,
    this.duration = const Duration(milliseconds: 420),
  });

  final int minorUnits;
  final CurrencyConfig currency;
  final TextStyle? style;
  final bool showSign;
  final bool compactZeroDecimals;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? Theme.of(context).textTheme.bodyMedium)
        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: minorUnits.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            MoneyFormatter.format(
              value.round(),
              currency,
              showSign: showSign,
              compactZeroDecimals: compactZeroDecimals,
            ),
            style: effectiveStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      },
    );
  }
}
