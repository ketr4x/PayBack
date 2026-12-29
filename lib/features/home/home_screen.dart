import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/money_formatter.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/friend_form_sheet.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/payback_logo.dart';
import '../../shared/widgets/payment_sheet.dart';
import '../../shared/widgets/purchase_card.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/status_badge.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insightsAsync = ref.watch(insightsProvider);
    final summariesAsync = ref.watch(friendSummariesProvider);
    final purchasesAsync = ref.watch(purchasesProvider);
    final squadsAsync = ref.watch(squadsProvider);
    final currency = ref.watch(currencyProvider);
    final settings = ref.watch(settingsProvider);

    final insights = insightsAsync.value;
    final summaries = summariesAsync.value ?? const <FriendSummary>[];
    final purchases = purchasesAsync.value ?? const <PurchaseDetail>[];
    final squads = squadsAsync.value ?? const <SquadWithMembers>[];

    final isInitialLoading = (insightsAsync.isLoading && insights == null) ||
        (purchasesAsync.isLoading && !purchasesAsync.hasValue);
    final hasLoadError = (purchasesAsync.hasError && !purchasesAsync.hasValue) ||
        (summariesAsync.hasError && !summariesAsync.hasValue);

    final owingFriends =
        summaries.where((s) => s.totalOwedMinor > 0).toList(growable: false);
    final overduePurchases = purchases
        .where((p) => p.isOverdue)
        .toList(growable: false)
      ..sort((a, b) {
        final aDate = a.dueDate ?? a.purchaseDate;
        final bDate = b.dueDate ?? b.purchaseDate;
        return aDate.compareTo(bDate);
      });
    final recentPurchases = purchases.take(5).toList(growable: false);
    final hasAnyRecords =
        purchases.isNotEmpty || summaries.isNotEmpty || squads.isNotEmpty;
    final showOnboarding = !isInitialLoading &&
        !hasLoadError &&
        !hasAnyRecords &&
        !settings.onboardingDismissed;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PayBackLogo(size: 34),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'PayBack',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () {
              HapticFeedback.selectionClick();
              context.push('/settings');
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: isInitialLoading
          ? const Center(child: CircularProgressIndicator())
          : hasLoadError
              ? AdaptivePageBody(
                  maxWidth: 760,
                  child: EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'Could not load your data',
                    subtitle:
                        'Something went wrong while reading local records. Try again or check Settings.',
                    actionLabel: 'Retry',
                    onAction: () {
                      HapticFeedback.lightImpact();
                      ref.invalidate(purchasesProvider);
                      ref.invalidate(friendsProvider);
                      ref.invalidate(squadsProvider);
                    },
                  ),
                )
              : AdaptivePageBody(
                  maxWidth: 760,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      if (showOnboarding) ...[
                        _OnboardingCard(
                          onLoadDemo: () {
                            HapticFeedback.lightImpact();
                            _seedDemoData(
                              context,
                              ref,
                              confirmReplace: hasAnyRecords,
                            );
                          },
                          onAddFriend: () {
                            HapticFeedback.lightImpact();
                            _addFriend(context, ref);
                          },
                          onDismiss: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(repositoryProvider)
                                .updateSettings(onboardingDismissed: true);
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                      _HeroBalanceCard(
                        owedMinor: insights?.totalOwedToMeMinor ?? 0,
                        recoveredMinor: insights?.totalRecoveredMinor ?? 0,
                        recoveryRate: insights?.recoveryRate ?? 1.0,
                        activePurchasesCount:
                            insights?.activePurchasesCount ?? 0,
                        owingFriendsCount: owingFriends.length,
                        hasOverdue: owingFriends.any((f) => f.hasOverdue),
                        currency: currency,
                      ),
                      const SizedBox(height: 14),
                      _QuickActionsRow(
                        onNewPurchase: () {
                          HapticFeedback.lightImpact();
                          context.push('/purchases/new');
                        },
                        onAddFriend: () {
                          HapticFeedback.lightImpact();
                          _addFriend(context, ref);
                        },
                        onSquads: () {
                          HapticFeedback.selectionClick();
                          context.push('/squads');
                        },
                      ),
                      if (overduePurchases.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _OverdueAlertBanner(
                          overdueCount: overduePurchases.length,
                          oldestOverdue: overduePurchases.first,
                          currency: currency,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            context.push(
                              '/purchases/${overduePurchases.first.id}',
                            );
                          },
                        ),
                      ],
                      if (owingFriends.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        SectionHeader(
                          title: 'Who Owes You',
                          subtitle: owingFriends.length == 1
                              ? '1 friend with an open balance'
                              : '${owingFriends.length} friends with open balances',
                          actionLabel: 'See All',
                          onAction: () {
                            HapticFeedback.selectionClick();
                            context.go('/friends');
                          },
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 166,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            itemCount: owingFriends.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final summary = owingFriends[index];
                              return _OwingFriendSpotlightCard(
                                summary: summary,
                                currency: currency,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  context.push('/friends/${summary.friend.id}');
                                },
                                onQuickSettle: () {
                                  HapticFeedback.selectionClick();
                                  _quickSettleFriend(
                                    context,
                                    ref,
                                    summary,
                                    currency,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      SectionHeader(
                        title: 'Recent Purchases',
                        subtitle: purchases.isEmpty
                            ? null
                            : 'Latest shared outings & bills',
                        actionLabel: purchases.isNotEmpty ? 'See All' : null,
                        onAction: purchases.isNotEmpty
                            ? () {
                                HapticFeedback.selectionClick();
                                context.go('/purchases');
                              }
                            : null,
                      ),
                      const SizedBox(height: 10),
                      if (recentPurchases.isEmpty)
                        Card(
                          child: EmptyState(
                            icon: Icons.receipt_long_rounded,
                            title: 'No purchases yet',
                            subtitle:
                                'Covered cinema tickets, dinner, or a trip? Log it in seconds and track who has paid you back.',
                            actionLabel: 'New Purchase',
                            onAction: () {
                              HapticFeedback.lightImpact();
                              context.push('/purchases/new');
                            },
                            secondaryActionLabel: 'Load Demo Data',
                            onSecondaryAction: () {
                              HapticFeedback.lightImpact();
                              _seedDemoData(
                                context,
                                ref,
                                confirmReplace: hasAnyRecords,
                              );
                            },
                          ),
                        )
                      else
                        for (var i = 0; i < recentPurchases.length; i++) ...[
                          PurchaseCard(
                            purchase: recentPurchases[i],
                            currency: currency,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              context
                                  .push('/purchases/${recentPurchases[i].id}');
                            },
                          ),
                          if (i < recentPurchases.length - 1)
                            const SizedBox(height: 12),
                        ],
                    ],
                  ),
                ),
    );
  }

  Future<void> _seedDemoData(
    BuildContext context,
    WidgetRef ref, {
    required bool confirmReplace,
  }) async {
    if (confirmReplace) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace existing data?'),
          content: const Text(
            'Loading demo data will replace your existing friends, squads, and purchases with sample records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Load Demo Data'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await ref.read(repositoryProvider).seedDemoData();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Loaded sample friends, squads, and purchases.'),
      ),
    );
  }

  Future<void> _addFriend(BuildContext context, WidgetRef ref) async {
    final result = await showFriendFormSheet(context);
    if (result == null) return;
    await ref.read(repositoryProvider).createFriend(
          name: result.name,
          handle: result.handle,
          note: result.note,
          avatarColor: result.avatarColor,
          emoji: result.emoji,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${result.name} to your friends.')),
    );
  }

  Future<void> _quickSettleFriend(
    BuildContext context,
    WidgetRef ref,
    FriendSummary summary,
    CurrencyConfig currency,
  ) async {
    final sheetResult = await showRecordPaymentSheet(
      context,
      title: 'Settle with ${summary.friend.name}',
      subtitle: 'Applied oldest-first across ${summary.unpaidSharesCount} '
          'unpaid ${summary.unpaidSharesCount == 1 ? 'item' : 'items'}.',
      remainingMinor: summary.totalOwedMinor,
      currency: currency,
      confirmLabel: 'Apply Payment',
    );
    if (sheetResult == null) return;

    final repo = ref.read(repositoryProvider);
    final result = await repo.settleFriendFifo(
      friendId: summary.friend.id,
      amountMinor: sheetResult.amountMinor,
      method: sheetResult.method,
      note: sheetResult.note,
      paidAt: sheetResult.paidAt,
    );
    if (!context.mounted) return;
    if (result.appliedMinor <= 0) return;

    HapticFeedback.mediumImpact();
    final formatted = MoneyFormatter.format(result.appliedMinor, currency);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Recorded $formatted from ${summary.friend.name}.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.deletePaymentBatch(result.batchId),
        ),
      ),
    );
  }
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.onLoadDemo,
    required this.onAddFriend,
    required this.onDismiss,
  });

  final VoidCallback onLoadDemo;
  final VoidCallback onAddFriend;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark
            ? PayBackColors.emeraldSoftDark.withValues(alpha: 0.45)
            : PayBackColors.emeraldSoftLight.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: scheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome to PayBack',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Track group purchases you fronted, record partial or instant repayments, and send friendly reminders.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            height: 1.35,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onLoadDemo,
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: const Text('Load Demo Data'),
              ),
              OutlinedButton.icon(
                onPressed: onAddFriend,
                style: OutlinedButton.styleFrom(
                  backgroundColor: Theme.of(context).cardTheme.color,
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Add First Friend'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  const _HeroBalanceCard({
    required this.owedMinor,
    required this.recoveredMinor,
    required this.recoveryRate,
    required this.activePurchasesCount,
    required this.owingFriendsCount,
    required this.hasOverdue,
    required this.currency,
  });

  final int owedMinor;
  final int recoveredMinor;
  final double recoveryRate;
  final int activePurchasesCount;
  final int owingFriendsCount;
  final bool hasOverdue;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final clampedRate = recoveryRate.clamp(0.0, 1.0);
    final pct = (clampedRate * 100).round();
    final purchasesLabel = activePurchasesCount == 1
        ? '1 active purchase'
        : '$activePurchasesCount active purchases';
    final friendsLabel = owingFriendsCount == 1
        ? '1 friend owes you'
        : '$owingFriendsCount friends owe you';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: PayBackColors.emeraldDeep.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFF047857),
                Color(0xFF059669),
                Color(0xFF0D9488),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              // Subtle fintech card sheen radial highlight layers
              Positioned(
                top: -54,
                right: -36,
                child: IgnorePointer(
                  child: Container(
                    width: 184,
                    height: 184,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.20),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -68,
                left: -32,
                child: IgnorePointer(
                  child: Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.13),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 28,
                right: 48,
                child: IgnorePointer(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Owed to You',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (hasOverdue)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: PayBackColors.rose.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Overdue',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (owedMinor == 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'All Settled',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AnimatedMoneyText(
                      owedMinor,
                      currency: currency,
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.1,
                          ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$purchasesLabel · $friendsLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 5,
                        width: double.infinity,
                        color: Colors.white.withValues(alpha: 0.22),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: clampedRate),
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) {
                            return FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: value,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _HeroMetricPill(
                            icon: Icons.south_west_rounded,
                            label: 'Collected',
                            valueChild: AnimatedMoneyText(
                              recoveredMinor,
                              currency: currency,
                              compactZeroDecimals: true,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _HeroMetricPill(
                            icon: Icons.trending_up_rounded,
                            label: 'Recovery Rate',
                            valueChild: Text(
                              '$pct%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroMetricPill extends StatelessWidget {
  const _HeroMetricPill({
    required this.icon,
    required this.label,
    required this.valueChild,
  });

  final IconData icon;
  final String label;
  final Widget valueChild;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                valueChild,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverdueAlertBanner extends StatelessWidget {
  const _OverdueAlertBanner({
    required this.overdueCount,
    required this.oldestOverdue,
    required this.currency,
    required this.onTap,
  });

  final int overdueCount;
  final PurchaseDetail oldestOverdue;
  final CurrencyConfig currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final roseAccent = isDark ? const Color(0xFFFB7185) : PayBackColors.rose;
    final remainingLabel = MoneyFormatter.format(
      oldestOverdue.remainingMinor,
      currency,
      compactZeroDecimals: true,
    );

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? PayBackColors.roseSoftDark.withValues(alpha: 0.45)
            : PayBackColors.roseSoftLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: PayBackColors.rose.withValues(alpha: isDark ? 0.45 : 0.28),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: PayBackColors.rose
                        .withValues(alpha: isDark ? 0.24 : 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: roseAccent,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        overdueCount == 1
                            ? '1 overdue purchase'
                            : '$overdueCount overdue purchases',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: roseAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${oldestOverdue.title} · $remainingLabel left',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: roseAccent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow({
    required this.onNewPurchase,
    required this.onAddFriend,
    required this.onSquads,
  });

  final VoidCallback onNewPurchase;
  final VoidCallback onAddFriend;
  final VoidCallback onSquads;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickActionButton(
            icon: Icons.add_rounded,
            label: 'New Purchase',
            accentColor: PayBackColors.emerald,
            isPrimary: true,
            onTap: onNewPurchase,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickActionButton(
            icon: Icons.person_add_alt_1_rounded,
            label: 'Add Friend',
            accentColor: PayBackColors.sky,
            onTap: onAddFriend,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickActionButton(
            icon: Icons.groups_rounded,
            label: 'Squads',
            accentColor: const Color(0xFF7C3AED),
            onTap: onSquads,
          ),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
    this.isPrimary = false,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isPrimary
                      ? scheme.primary
                      : accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: isPrimary ? scheme.onPrimary : accentColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwingFriendSpotlightCard extends StatelessWidget {
  const _OwingFriendSpotlightCard({
    required this.summary,
    required this.currency,
    required this.onTap,
    required this.onQuickSettle,
  });

  final FriendSummary summary;
  final CurrencyConfig currency;
  final VoidCallback onTap;
  final VoidCallback onQuickSettle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final oldestLabel = summary.oldestUnpaidDate != null
        ? DateHelpers.relativeDayLabel(summary.oldestUnpaidDate!)
        : null;

    return SizedBox(
      width: 186,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FriendAvatar(
                      name: summary.friend.name,
                      colorValue: summary.friend.avatarColor,
                      emoji: summary.friend.emoji,
                      radius: 20,
                    ),
                    const Spacer(),
                    IconButton.filledTonal(
                      tooltip: 'Quick settle',
                      onPressed: onQuickSettle,
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.primary,
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  summary.friend.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${summary.unpaidSharesCount} unpaid'
                  '${oldestLabel != null ? ' · $oldestLabel' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                      ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: MoneyText(
                        summary.totalOwedMinor,
                        currency: currency,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: summary.hasOverdue
                                  ? PayBackColors.rose
                                  : scheme.primary,
                            ),
                      ),
                    ),
                    if (summary.hasOverdue) ...[
                      const SizedBox(width: 4),
                      const StatusBadge(
                        label: 'Overdue',
                        tone: BadgeTone.rose,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
