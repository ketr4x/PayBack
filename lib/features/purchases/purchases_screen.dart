import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/categories.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/progress_bar.dart';
import '../../shared/widgets/purchase_card.dart';
import '../../shared/widgets/status_badge.dart';

enum _Status {
  all('All'),
  pending('Pending'),
  overdue('Overdue'),
  settled('Settled');

  const _Status(this.label);
  final String label;
}

enum _Sort {
  newest('Newest first'),
  oldest('Oldest unpaid first'),
  remaining('Highest remaining'),
  total('Highest total');

  const _Sort(this.label);
  final String label;
}

class PurchasesScreen extends ConsumerStatefulWidget {
  const PurchasesScreen({super.key});
  @override
  ConsumerState<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends ConsumerState<PurchasesScreen> {
  final _search = TextEditingController();
  _Status _status = _Status.all;
  _Sort _sort = _Sort.newest;
  PurchaseCategory? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _compare(PurchaseDetail a, PurchaseDetail b) {
    final order = switch (_sort) {
      _Sort.newest => b.purchaseDate.compareTo(a.purchaseDate),
      _Sort.oldest =>
        a.isFullySettled == b.isFullySettled
            ? a.purchaseDate.compareTo(b.purchaseDate)
            : a.isFullySettled
            ? 1
            : -1,
      _Sort.remaining => b.remainingMinor.compareTo(a.remainingMinor),
      _Sort.total => b.totalMinor.compareTo(a.totalMinor),
    };
    return order != 0 ? order : b.createdAt.compareTo(a.createdAt);
  }

  Widget _chips(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 8, children: children),
  );

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencyProvider);
    final scheme = Theme.of(context).colorScheme;
    final query = _search.text.trim().toLowerCase();
    final data = ref.watch(purchasesProvider);
    final results = (data.value ?? <PurchaseDetail>[]).where((p) {
      if (_category != null && p.category != _category) return false;
      final matches = switch (_status) {
        _Status.all => true,
        _Status.pending => !p.isFullySettled,
        _Status.overdue => p.isOverdue,
        _Status.settled => p.isFullySettled,
      };
      return matches &&
          (query.isEmpty ||
              [
                p.title,
                p.location,
                p.notes,
                ...p.shares.map((s) => s.friend.name),
              ].any((v) => v?.toLowerCase().contains(query) ?? false));
    }).toList()..sort(_compare);
    final total = results.fold<int>(0, (sum, p) => sum + p.remainingMinor);
    final filtered =
        query.isNotEmpty || _category != null || _status != _Status.all;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: 'Sort purchases',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (v) {
              HapticFeedback.selectionClick();
              setState(() => _sort = v);
            },
            itemBuilder: (_) => [
              for (final s in _Sort.values)
                CheckedPopupMenuItem(
                  value: s,
                  checked: s == _sort,
                  child: Text(s.label),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'newPurchase',
        onPressed: () {
          HapticFeedback.lightImpact();
          context.push('/purchases/new');
        },
        icon: const Icon(Icons.add),
        label: const Text('New Purchase'),
      ),
      body: SafeArea(
        child: AdaptivePageBody(
          maxWidth: 760,
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
            itemCount: results.isEmpty ? 2 : results.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search purchases or friends',
                        filled: true,
                        fillColor: scheme.surface,
                        prefixIconColor: scheme.primary,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(color: scheme.outlineVariant),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(
                            color: scheme.primary,
                            width: 1.5,
                          ),
                        ),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _chips([
                      for (final s in _Status.values)
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(s.label),
                          selected: s == _status,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() => _status = s);
                          },
                        ),
                    ]),
                    _chips([
                      for (final c in PurchaseCategory.values)
                        FilterChip(
                          avatar: Icon(c.icon, color: c.color, size: 18),
                          label: Text(c.label),
                          selected: c == _category,
                          onSelected: (v) {
                            HapticFeedback.selectionClick();
                            setState(() => _category = v ? c : null);
                          },
                        ),
                    ]),
                    if (data.hasValue)
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: PayBackColors.emerald.withValues(alpha: .11),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: DefaultTextStyle(
                          style: Theme.of(context).textTheme.labelLarge!
                              .copyWith(
                                color: scheme.brightness == Brightness.dark
                                    ? PayBackColors.emeraldSoftLight
                                    : PayBackColors.emeraldForest,
                              ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 4,
                            spacing: 12,
                            children: [
                              Text(
                                '${results.length} ${results.length == 1 ? 'purchase' : 'purchases'}',
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 6,
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: AnimatedMoneyText(
                                        total,
                                        currency: currency,
                                        style: DefaultTextStyle.of(context)
                                            .style
                                            .copyWith(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: scheme.primary,
                                            ),
                                      ),
                                    ),
                                  ),
                                  const Text('remaining'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              }
              if (results.isEmpty) {
                if (data.hasError) {
                  return EmptyState(
                    icon: Icons.cloud_off,
                    title: 'Couldn’t load purchases',
                    subtitle: 'Try loading your purchases again.',
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(purchasesProvider),
                  );
                }
                if (data.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                return filtered
                    ? EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matches',
                        subtitle: 'Try another name or broaden your filters.',
                        actionLabel: 'Clear filters',
                        onAction: () => setState(() {
                          _search.clear();
                          _category = null;
                          _status = _Status.all;
                        }),
                      )
                    : const EmptyState(
                        icon: Icons.receipt_long_rounded,
                        title: 'No purchases yet',
                        subtitle: 'Tap New Purchase to split a bill and track repayments.',
                      );
              }
              final p = results[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    void open() => context.push('/purchases/${p.id}');
                    if (constraints.maxWidth >= 440) {
                      return PurchaseCard(
                        purchase: p,
                        currency: currency,
                        onTap: open,
                      );
                    }
                    return _compactCard(context, p, currency, open);
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _compactCard(
    BuildContext context,
    PurchaseDetail p,
    CurrencyConfig currency,
    VoidCallback open,
  ) {
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 10,
                children: [
                  CircleAvatar(
                    backgroundColor: p.category.color.withValues(alpha: .13),
                    child: Icon(p.category.icon, color: p.category.color),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium,
                        ),
                        Text(
                          [
                            DateHelpers.relativeDayLabel(p.purchaseDate),
                            p.splitMode.label,
                            ?p.location,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              CollectionProgressBar(
                progress: p.collectionProgress,
                isOverdue: p.isOverdue,
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    label: p.isFullySettled
                        ? 'Settled'
                        : p.isOverdue
                        ? 'Overdue'
                        : '${p.settledFriendCount}/${p.totalFriendCount} paid',
                    tone: p.isFullySettled
                        ? BadgeTone.emerald
                        : p.isOverdue
                        ? BadgeTone.rose
                        : BadgeTone.sky,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AnimatedMoneyText(
                        p.isFullySettled ? p.totalMinor : p.remainingMinor,
                        currency: currency,
                        style: text.titleMedium,
                      ),
                      Text(
                        p.isFullySettled ? 'total' : 'left to collect',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
