import 'package:material_ui/material_ui.dart';

import '../../core/constants/currencies.dart';
import 'animated_money_text.dart';

/// Search and summarize the visible results in the Friends and Purchases lists.
class DirectoryHeader extends StatelessWidget {
  const DirectoryHeader({
    super.key,
    required this.search,
    required this.onSearchChanged,
    required this.hint,
    required this.filters,
    required this.count,
    required this.itemLabel,
    required this.totalMinor,
    required this.currency,
    this.categories = const [],
  });

  final TextEditingController search;
  final VoidCallback onSearchChanged;
  final String hint;
  final List<Widget> filters;
  final List<Widget> categories;
  final int count;
  final String itemLabel;
  final int totalMinor;
  final CurrencyConfig currency;

  Widget _chips(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 8, children: children),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: search,
          onChanged: (_) => onSearchChanged(),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      search.clear();
                      onSearchChanged();
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        _chips(filters),
        if (categories.isNotEmpty) _chips(categories),
        if (count > 0)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  '$count $itemLabel${count == 1 ? '' : 's'}',
                  style: text.labelLarge,
                ),
                if (totalMinor > 0)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        AnimatedMoneyText(
                          totalMinor,
                          currency: currency,
                          style: text.titleMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text('owed to you', style: text.labelLarge),
                      ],
                    ),
                  )
                else
                  Text('Nothing owed', style: text.labelLarge),
              ],
            ),
          ),
      ],
    );
  }
}
