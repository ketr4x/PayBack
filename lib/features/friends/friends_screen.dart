import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/directory_header.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/friend_form_sheet.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/status_badge.dart';

enum _FriendFilter {
  all('All'),
  owing('Owes you'),
  overdue('Overdue'),
  settled('Settled');

  const _FriendFilter(this.label);
  final String label;

  bool matches(FriendSummary summary) => switch (this) {
    all => true,
    owing => !summary.isSettled,
    overdue => summary.hasOverdue,
    settled => summary.isSettled && summary.totalSharesCount > 0,
  };
}

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _search = TextEditingController();
  _FriendFilter _filter = _FriendFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() {
    FocusScope.of(context).unfocus();
    setState(() {
      _search.clear();
      _filter = _FriendFilter.all;
    });
  }

  Future<void> _addFriend() async {
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    final result = await showFriendFormSheet(context);
    if (!mounted || result == null) return;
    final String id;
    try {
      id = await ref
          .read(repositoryProvider)
          .createFriend(
            name: result.name,
            handle: result.handle,
            note: result.note,
            avatarColor: result.avatarColor,
            emoji: result.emoji,
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t save this friend. Please try again.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    _clearFilters();
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${result.name}.'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () {
            if (mounted) context.push('/friends/$id');
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summaries = ref.watch(friendSummariesProvider);
    final currency = ref.watch(currencyProvider);
    final showAddButton =
        (summaries.value?.isNotEmpty ?? false) &&
        MediaQuery.viewInsetsOf(context).bottom == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              onPressed: () {
                HapticFeedback.selectionClick();
                context.push('/squads');
              },
              icon: const Icon(Icons.groups_rounded, size: 18),
              label: const Text('Squads'),
            ),
          ),
        ],
      ),
      floatingActionButton: showAddButton
          ? FloatingActionButton.extended(
              heroTag: 'addFriend',
              onPressed: _addFriend,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Friend'),
            )
          : null,
      body: SafeArea(
        child: AdaptivePageBody(
          maxWidth: 760,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              summaries.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'Couldn’t load friends',
                    subtitle: 'Try loading your friends and balances again.',
                    actionLabel: 'Retry',
                    onAction: () {
                      ref.invalidate(friendsProvider);
                      ref.invalidate(purchasesProvider);
                    },
                  ),
                ),
                data: (friends) => friends.isEmpty
                    ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No friends yet',
                          subtitle: 'Enter a name to start splitting purchases and tracking repayments.',
                          actionLabel: 'Add Friend',
                          onAction: _addFriend,
                        ),
                      )
                    : _directory(friends, currency),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _directory(List<FriendSummary> friends, CurrencyConfig currency) {
    final query = _search.text.trim().toLowerCase();
    final results = friends
        .where(
          (s) =>
              _filter.matches(s) &&
              (query.isEmpty ||
                  s.friend.name.toLowerCase().contains(query) ||
                  (s.friend.handle?.toLowerCase().contains(query) ?? false)),
        )
        .toList();
    final total = results.fold<int>(0, (sum, s) => sum + s.totalOwedMinor);

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      sliver: SliverList.builder(
        itemCount: results.isEmpty ? 2 : results.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return DirectoryHeader(
              search: _search,
              onSearchChanged: () => setState(() {}),
              hint: 'Search name or handle',
              count: results.length,
              itemLabel: 'friend',
              totalMinor: total,
              currency: currency,
              filters: [
                for (final filter in _FriendFilter.values)
                  ChoiceChip(
                    label: Text(filter.label),
                    showCheckmark: false,
                    selected: _filter == filter,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _filter = filter);
                    },
                  ),
              ],
            );
          }
          if (results.isEmpty) {
            return EmptyState(
              icon: Icons.search_off_rounded,
              title: 'No matching friends',
              subtitle: 'Try another name or change the filter.',
              actionLabel: 'Clear filters',
              onAction: _clearFilters,
            );
          }
          final summary = results[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FriendListCard(
              summary: summary,
              currency: currency,
              onTap: () {
                HapticFeedback.selectionClick();
                context.push('/friends/${summary.friend.id}');
              },
            ),
          );
        },
      ),
    );
  }
}

class _FriendListCard extends StatelessWidget {
  const _FriendListCard({
    required this.summary,
    required this.currency,
    required this.onTap,
  });

  final FriendSummary summary;
  final CurrencyConfig currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final friend = summary.friend;
    final isSettled = summary.isSettled;
    final oldestLabel = summary.oldestUnpaidDate != null
        ? DateHelpers.relativeDayLabel(summary.oldestUnpaidDate!)
        : null;

    final subtitleText = !isSettled
        ? '${summary.unpaidSharesCount} unpaid'
              '${oldestLabel != null ? ' · oldest $oldestLabel' : ''}'
        : (summary.totalSharesCount > 0
              ? '${summary.totalSharesCount} paid'
              : 'No splits yet');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              FriendAvatar(
                name: friend.name,
                colorValue: friend.avatarColor,
                emoji: friend.emoji,
                radius: 22,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      friend.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (friend.handle?.isNotEmpty ?? false)
                      Text(
                        friend.handle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (summary.avgPaybackDays != null ||
                        summary.hasOverdue) ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (summary.hasOverdue)
                            const StatusBadge(
                              label: 'Overdue',
                              tone: BadgeTone.rose,
                              icon: Icons.schedule_rounded,
                            ),
                          if (summary.avgPaybackDays != null)
                            StatusBadge(
                              label: DateHelpers.paybackDurationLabel(
                                summary.avgPaybackDays!,
                              ),
                              tone: BadgeTone.neutral,
                              icon: Icons.bolt_rounded,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (summary.totalSharesCount > 0) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 92),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: !isSettled
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              MoneyText(
                                summary.totalOwedMinor,
                                currency: currency,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: summary.hasOverdue
                                          ? PayBackColors.rose
                                          : scheme.primary,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'owes you',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontSize: 11),
                              ),
                            ],
                          )
                        : const StatusBadge(
                            label: 'Settled',
                            tone: BadgeTone.emerald,
                            icon: Icons.check_rounded,
                          ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
