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
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/friend_form_sheet.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/status_badge.dart';

enum _FriendFilter { all, owing, settled }

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  _FriendFilter _filter = _FriendFilter.all;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _addFriend() async {
    HapticFeedback.lightImpact();
    final result = await showFriendFormSheet(context);
    if (result == null) return;
    await ref.read(repositoryProvider).createFriend(
          name: result.name,
          handle: result.handle,
          note: result.note,
          avatarColor: result.avatarColor,
          emoji: result.emoji,
        );
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${result.name}.')),
    );
  }

  void _selectFilter(_FriendFilter next) {
    if (_filter == next) return;
    HapticFeedback.selectionClick();
    setState(() => _filter = next);
  }

  @override
  Widget build(BuildContext context) {
    final summariesAsync = ref.watch(friendSummariesProvider);
    final currency = ref.watch(currencyProvider);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: FilledButton.tonalIcon(
              onPressed: () {
                HapticFeedback.selectionClick();
                context.push('/squads');
              },
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.groups_rounded, size: 18),
              label: const Text('Squads'),
            ),
          ),
          IconButton(
            tooltip: 'Add Friend',
            onPressed: _addFriend,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addFriend,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Friend'),
      ),
      body: AdaptivePageBody(
        maxWidth: 760,
        child: summariesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load friends: $err'),
            ),
          ),
          data: (allSummaries) {
            if (allSummaries.isEmpty) {
              return EmptyState(
                icon: Icons.people_outline_rounded,
                title: 'No friends added yet',
                subtitle:
                    'Add friends you split cinema tickets, dinners, or trips with to track balances and payback speeds.',
                actionLabel: 'Add Friend',
                onAction: _addFriend,
              );
            }

            final owingCount =
                allSummaries.where((s) => s.totalOwedMinor > 0).length;
            final settledCount = allSummaries.length - owingCount;
            final totalOwedMinor = allSummaries.fold<int>(
              0,
              (sum, s) => sum + s.totalOwedMinor,
            );

            final q = _query.trim().toLowerCase();
            final filtered = allSummaries.where((s) {
              final matchesFilter = switch (_filter) {
                _FriendFilter.all => true,
                _FriendFilter.owing => !s.isSettled,
                _FriendFilter.settled => s.isSettled,
              };
              if (!matchesFilter) return false;
              if (q.isEmpty) return true;
              final inName = s.friend.name.toLowerCase().contains(q);
              final inHandle =
                  (s.friend.handle ?? '').toLowerCase().contains(q);
              return inName || inHandle;
            }).toList(growable: false);

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (value) => setState(() => _query = value),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search by name or handle...',
                          isDense: true,
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear',
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                  icon:
                                      const Icon(Icons.close_rounded, size: 18),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 11),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: Text('All (${allSummaries.length})'),
                              selected: _filter == _FriendFilter.all,
                              onSelected: (_) =>
                                  _selectFilter(_FriendFilter.all),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text('Owing You ($owingCount)'),
                              selected: _filter == _FriendFilter.owing,
                              onSelected: (_) =>
                                  _selectFilter(_FriendFilter.owing),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text('Settled ($settledCount)'),
                              selected: _filter == _FriendFilter.settled,
                              onSelected: (_) =>
                                  _selectFilter(_FriendFilter.settled),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 11),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(
                            alpha: isDark ? 0.55 : 0.72,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: scheme.outline.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: totalOwedMinor > 0
                                    ? scheme.primary
                                    : scheme.outline,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                '${allSummaries.length} '
                                '${allSummaries.length == 1 ? 'friend' : 'friends'} · '
                                '$owingCount '
                                '${owingCount == 1 ? 'owes' : 'owe'} you',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (totalOwedMinor > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer
                                      .withValues(alpha: isDark ? 0.8 : 0.9),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: AnimatedMoneyText(
                                  totalOwedMinor,
                                  currency: currency,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        color: scheme.onPrimaryContainer,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                ),
                              )
                            else
                              Text(
                                'All settled',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? SingleChildScrollView(
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No matching friends',
                            subtitle:
                                'Try a different search term or switch the filter above.',
                            actionLabel: 'Clear Filters',
                            onAction: () {
                              HapticFeedback.selectionClick();
                              _searchCtrl.clear();
                              setState(() {
                                _query = '';
                                _filter = _FriendFilter.all;
                              });
                            },
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final summary = filtered[index];
                            return _FriendListCard(
                              summary: summary,
                              currency: currency,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                context.push('/friends/${summary.friend.id}');
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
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
        : (summary.totalSharesCount > 0 ? 'All settled' : 'No splits yet');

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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            friend.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (friend.handle != null &&
                            friend.handle!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              friend.handle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontSize: 12),
                            ),
                          ),
                        ],
                      ],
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
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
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
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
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
          ),
        ),
      ),
    );
  }
}
