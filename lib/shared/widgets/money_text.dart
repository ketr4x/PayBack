import 'package:material_ui/material_ui.dart';

import '../../core/constants/currencies.dart';
import '../../core/utils/money_formatter.dart';

class MoneyText extends StatelessWidget {
  const MoneyText(
    this.minorUnits, {
    super.key,
    required this.currency,
    this.style,
    this.showSign = false,
    this.compactZeroDecimals = false,
    this.maxLines = 1,
  });

  final int minorUnits;
  final CurrencyConfig currency;
  final TextStyle? style;
  final bool showSign;
  final bool compactZeroDecimals;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? Theme.of(context).textTheme.bodyMedium)
        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        MoneyFormatter.format(
          minorUnits,
          currency,
          showSign: showSign,
          compactZeroDecimals: compactZeroDecimals,
        ),
        style: effectiveStyle,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
