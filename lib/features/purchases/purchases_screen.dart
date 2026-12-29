import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/directory_header.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/purchase_card.dart';

enum _Status {
  all('All'),
  pending('Open'),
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

  void _newPurchase() {
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    context.push('/purchases/new');
  }

  void _clearFilters() {
    FocusScope.of(context).unfocus();
    setState(() {
      _search.clear();
      _category = null;
      _status = _Status.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencyProvider);
    final query = _search.text.trim().toLowerCase();
    final data = ref.watch(purchasesProvider);
    final purchases = data.value ?? const <PurchaseDetail>[];
    final categories = purchases.map((p) => p.category).toSet();
    final results = purchases.where((p) {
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
                p.category.label,
                ...p.items.map((item) => item.name),
                ...p.shares.map((s) => s.friend.name),
                ...p.shares.map((s) => s.friend.handle),
              ].any((v) => v?.toLowerCase().contains(query) ?? false));
    }).toList()..sort(_compare);
    final total = results.fold<int>(0, (sum, p) => sum + p.remainingMinor);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [
          if (purchases.isNotEmpty)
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
      floatingActionButton:
          purchases.isNotEmpty && MediaQuery.viewInsetsOf(context).bottom == 0
          ? FloatingActionButton.extended(
              heroTag: 'newPurchase',
              onPressed: _newPurchase,
              icon: const Icon(Icons.add),
              label: const Text('New Purchase'),
            )
          : null,
      body: SafeArea(
        child: AdaptivePageBody(
          maxWidth: 760,
          child: purchases.isEmpty
              ? CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: data.hasError
                          ? EmptyState(
                              icon: Icons.error_outline_rounded,
                              title: 'Couldn’t load purchases',
                              subtitle: 'Try loading your purchases again.',
                              actionLabel: 'Retry',
                              onAction: () => ref.invalidate(purchasesProvider),
                            )
                          : data.isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : EmptyState(
                              icon: Icons.receipt_long_rounded,
                              title: 'No purchases yet',
                              subtitle: 'Add a bill and choose who shared it. PayBack calculates each share and tracks repayments.',
                              actionLabel: 'New Purchase',
                              onAction: _newPurchase,
                            ),
                    ),
                  ],
                )
              : ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
                  itemCount: results.isEmpty ? 2 : results.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return DirectoryHeader(
                        search: _search,
                        onSearchChanged: () => setState(() {}),
                        hint: 'Search purchases or friends',
                        count: results.length,
                        itemLabel: 'purchase',
                        totalMinor: total,
                        currency: currency,
                        filters: [
                          for (final filter in _Status.values)
                            ChoiceChip(
                              label: Text(filter.label),
                              showCheckmark: false,
                              selected: _status == filter,
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                setState(() => _status = filter);
                              },
                            ),
                        ],
                        categories: [
                          if (categories.length > 1 || _category != null)
                            for (final c in PurchaseCategory.values)
                              if (categories.contains(c) || c == _category)
                                FilterChip(
                                  avatar: Icon(
                                    c.icon,
                                    color: c.color,
                                    size: 18,
                                  ),
                                  label: Text(c.label),
                                  selected: c == _category,
                                  onSelected: (selected) {
                                    HapticFeedback.selectionClick();
                                    setState(
                                      () => _category = selected ? c : null,
                                    );
                                  },
                                ),
                        ],
                      );
                    }
                    if (results.isEmpty) {
                      return EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching purchases',
                        subtitle: 'Try another name or change your filters.',
                        actionLabel: 'Clear filters',
                        onAction: _clearFilters,
                      );
                    }
                    final p = results[index - 1];
                    return Padding(
                      key: ValueKey(p.id),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PurchaseCard(
                        purchase: p,
                        currency: currency,
                        onTap: () => context.push('/purchases/${p.id}'),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
