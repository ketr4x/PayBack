import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/constants/avatar_colors.dart';
import '../../core/constants/categories.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/money_formatter.dart';
import '../../core/utils/reminder_formatter.dart';
import '../../data/database/app_database.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/friend_form_sheet.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/payment_sheet.dart';
import '../../shared/widgets/progress_bar.dart';
import '../../shared/widgets/status_badge.dart';

class FriendProfileScreen extends ConsumerStatefulWidget {
  const FriendProfileScreen({super.key, required this.friendId});

  final String friendId;

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  int _selectedTab = 0;

  void _notify(String message, {Future<void> Function()? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: () => _save(undo)),
        ),
      );
  }

  Future<void> _save(Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stack) {
      debugPrint('Could not update friend: $error\n$stack');
      _notify('Could not save your changes. Please try again.');
    }
  }

  String _firstName(String fullName) {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return 'Friend';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String _buildReminderMessage(
    FriendDetailData detail,
    CurrencyConfig currency,
    AppSettingsData settings,
  ) {
    final items = detail.unpaidShares
        .map(
          (s) => ReminderItemLine(
            purchaseTitle: s.purchaseTitle ?? 'Shared purchase',
            date: s.purchaseDate ?? DateTime.now(),
            remainingMinor: s.remainingMinor,
            totalShareMinor: s.shareMinor,
          ),
        )
        .toList(growable: false);

    return ReminderFormatter.formatFriendReminder(
      friendName: _firstName(detail.summary.friend.name),
      unpaidItems: items,
      currency: currency,
      paymentDetails: settings.paymentDetails,
    );
  }

  Future<void> _editFriend(Friend friend) async {
    final result = await showFriendFormSheet(context, existing: friend);
    if (result == null || !mounted) return;
    await ref
        .read(repositoryProvider)
        .updateFriend(
          id: friend.id,
          name: result.name,
          handle: result.handle,
          note: result.note,
          avatarColor: result.avatarColor,
          emoji: result.emoji,
        );
    _notify('Updated ${result.name}.');
  }

  Future<void> _deleteFriend(Friend friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${friend.name}?'),
        content: const Text(
          'This permanently deletes their shares and payments. Purchases shared only with them will be deleted. Other purchase totals will be reduced by their share.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: PayBackColors.rose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(repositoryProvider).deleteFriend(widget.friendId);
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/friends');
    }
  }

  Future<void> _settleFriendFifo(
    FriendDetailData detail,
    CurrencyConfig currency,
  ) async {
    final friend = detail.summary.friend;
    final sheetResult = await showRecordPaymentSheet(
      context,
      title: 'Settle with ${friend.name}',
      subtitle: detail.unpaidShares.length > 1
          ? '${detail.unpaidShares.length} open purchases. The oldest is paid first.'
          : detail.unpaidShares.single.purchaseTitle ?? 'Shared purchase',
      remainingMinor: detail.summary.totalOwedMinor,
      currency: currency,
    );
    if (sheetResult == null || !mounted) return;

    final repo = ref.read(repositoryProvider);
    final result = await repo.settleFriendFifo(
      friendId: friend.id,
      amountMinor: sheetResult.amountMinor,
      method: sheetResult.method,
      note: sheetResult.note,
      paidAt: sheetResult.paidAt,
    );
    if (!mounted) return;
    if (result.appliedMinor <= 0) {
      _notify('No payment recorded. This balance has already been cleared.');
      return;
    }

    HapticFeedback.mediumImpact();
    final formatted = MoneyFormatter.format(result.appliedMinor, currency);
    final extra = result.unappliedMinor > 0
        ? ' ${MoneyFormatter.format(result.unappliedMinor, currency)} was not applied.'
        : '';
    _notify(
      'Recorded $formatted from ${friend.name}.$extra',
      undo: () => repo.deletePaymentBatch(result.batchId),
    );
  }

  Future<void> _copyReminder(
    String message,
    Friend friend, {
    BuildContext? sheet,
  }) async {
    HapticFeedback.selectionClick();
    try {
      await Clipboard.setData(ClipboardData(text: message));
      if (sheet != null && sheet.mounted) Navigator.of(sheet).pop();
      _notify('Reminder copied for ${friend.name}.');
    } on PlatformException {
      _notify('Could not copy the reminder. Try sharing it instead.');
    }
  }

  Future<void> _shareReminder(String message) async {
    HapticFeedback.selectionClick();
    try {
      await SharePlus.instance.share(ShareParams(text: message));
    } on PlatformException {
      _notify('Could not open sharing. Try copying the reminder instead.');
    }
  }

  Future<void> _showReminderPreviewSheet(
    FriendDetailData detail,
    CurrencyConfig currency,
    AppSettingsData settings,
  ) async {
    HapticFeedback.lightImpact();
    final message = _buildReminderMessage(detail, currency, settings);
    final friend = detail.summary.friend;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: _ReminderPreviewSheet(
          friend: friend,
          message: message,
          hasPaymentDetails: settings.paymentDetails.trim().isNotEmpty,
          onCopy: () => _copyReminder(message, friend, sheet: ctx),
          onShare: () => _shareReminder(message),
        ),
      ),
    );
  }

  Future<void> _markSharePaid(
    ShareDetail share,
    CurrencyConfig currency,
  ) async {
    final repo = ref.read(repositoryProvider);
    final paymentId = await repo.markSharePaid(shareId: share.id);
    if (!mounted) return;
    if (paymentId == null) {
      _notify('No payment recorded. This share is no longer outstanding.');
      return;
    }

    HapticFeedback.mediumImpact();
    final amountStr = MoneyFormatter.format(share.remainingMinor, currency);
    _notify(
      'Marked ${share.purchaseTitle ?? 'item'} ($amountStr) paid.',
      undo: () => repo.deletePayment(paymentId),
    );
  }

  Future<void> _recordPartialSharePayment(
    ShareDetail share,
    CurrencyConfig currency,
  ) async {
    final sheetResult = await showRecordPaymentSheet(
      context,
      title: share.purchaseTitle ?? 'Record Payment',
      subtitle: 'Payment from ${share.friend.name}',
      prefillFullAmount: false,
      remainingMinor: share.remainingMinor,
      currency: currency,
    );
    if (sheetResult == null || !mounted) return;

    final repo = ref.read(repositoryProvider);
    final paymentId = await repo.recordPayment(
      shareId: share.id,
      amountMinor: sheetResult.amountMinor,
      method: sheetResult.method,
      note: sheetResult.note,
      paidAt: sheetResult.paidAt,
    );
    if (!mounted) return;
    if (paymentId == null) {
      _notify('No payment recorded. This share is no longer outstanding.');
      return;
    }

    HapticFeedback.mediumImpact();
    final amountStr = MoneyFormatter.format(sheetResult.amountMinor, currency);
    _notify(
      'Recorded $amountStr for ${share.purchaseTitle ?? 'this purchase'}.',
      undo: () => repo.deletePayment(paymentId),
    );
  }

  Future<void> _undoPaymentRecord(
    PaymentRecord payment,
    CurrencyConfig currency,
  ) async {
    final amountStr = MoneyFormatter.format(payment.amountMinor, currency);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo payment?'),
        content: Text(
          'Remove the $amountStr payment for "${payment.purchaseTitle ?? 'this purchase'}"? The outstanding balance will increase by this amount.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: PayBackColors.rose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Undo Payment'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(repositoryProvider).deletePayment(payment.id);
    _notify('Removed $amountStr payment.');
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(friendDetailProvider(widget.friendId));
    final currency = ref.watch(currencyProvider);
    final settings = ref.watch(settingsProvider);

    final detail = detailAsync.value;
    final friend = detail?.summary.friend;

    return Scaffold(
      appBar: AppBar(
        title: Text(friend?.name ?? 'Friend'),
        actions: [
          if (friend != null) ...[
            IconButton(
              tooltip: 'Edit Friend',
              onPressed: () => _save(() => _editFriend(friend)),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete Friend',
              onPressed: () => _save(() => _deleteFriend(friend)),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      body: AdaptivePageBody(
        maxWidth: 720,
        child: detailAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load friend details: $err'),
            ),
          ),
          data: (data) {
            if (data == null) {
              return EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Friend not found',
                subtitle: 'This friend may have been removed.',
                actionLabel: 'Go Back',
                onAction: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/friends');
                  }
                },
              );
            }

            final summary = data.summary;
            final f = summary.friend;
            final owesMoney = summary.totalOwedMinor > 0;
            final firstName = _firstName(f.name);

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                _FriendHeroCard(summary: summary, currency: currency),
                const SizedBox(height: 14),
                // Primary Action Bar
                if (owesMoney) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        _save(() => _settleFriendFifo(data, currency));
                      },
                      icon: const Icon(Icons.check_circle_rounded),
                      label: const Text('Record Payment'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _copyReminder(
                            _buildReminderMessage(data, currency, settings),
                            f,
                          ),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text(
                            'Copy Reminder',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Preview reminder',
                        onPressed: () =>
                            _showReminderPreviewSheet(data, currency, settings),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Share reminder',
                        onPressed: () => _shareReminder(
                          _buildReminderMessage(data, currency, settings),
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.share_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      context.push(
                        '/purchases/new?friendId=${widget.friendId}',
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: Text(
                      'Split with $firstName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment<int>(
                      value: 0,
                      label: Text('Unpaid (${data.unpaidShares.length})'),
                      icon: const Icon(Icons.pending_actions_rounded, size: 18),
                    ),
                    const ButtonSegment<int>(
                      value: 1,
                      label: Text('History'),
                      icon: Icon(Icons.history_rounded, size: 18),
                    ),
                  ],
                  selected: {_selectedTab},
                  onSelectionChanged: (selection) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedTab = selection.first);
                  },
                ),
                const SizedBox(height: 16),
                if (_selectedTab == 0)
                  _buildUnpaidTab(data, currency)
                else
                  _buildHistoryTab(data, currency),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildUnpaidTab(FriendDetailData detail, CurrencyConfig currency) {
    if (detail.unpaidShares.isEmpty) {
      return Card(
        child: EmptyState(
          icon: Icons.verified_rounded,
          title: 'All settled up!',
          subtitle:
              '${detail.summary.friend.name} has no unpaid items right now.',
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < detail.unpaidShares.length; i++) ...[
          _UnpaidShareCard(
            share: detail.unpaidShares[i],
            currency: currency,
            onTap: () =>
                context.push('/purchases/${detail.unpaidShares[i].purchaseId}'),
            onMarkPaid: () =>
                _save(() => _markSharePaid(detail.unpaidShares[i], currency)),
            onPartial: () => _save(
              () =>
                  _recordPartialSharePayment(detail.unpaidShares[i], currency),
            ),
          ),
          if (i < detail.unpaidShares.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildHistoryTab(FriendDetailData detail, CurrencyConfig currency) {
    if (detail.payments.isEmpty && detail.settledShares.isEmpty) {
      return const Card(
        child: EmptyState(
          icon: Icons.history_rounded,
          title: 'No history yet',
          subtitle: 'Recorded payments and settled purchases with this friend will appear here.',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail.payments.isNotEmpty) ...[
          Text(
            'Payment Timeline (${detail.payments.length})',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < detail.payments.length; i++) ...[
                  _PaymentTimelineTile(
                    payment: detail.payments[i],
                    currency: currency,
                    onTap: detail.payments[i].purchaseId != null
                        ? () => context.push(
                            '/purchases/${detail.payments[i].purchaseId}',
                          )
                        : null,
                    onUndo: () => _save(
                      () => _undoPaymentRecord(detail.payments[i], currency),
                    ),
                  ),
                  if (i < detail.payments.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
        if (detail.settledShares.isNotEmpty) ...[
          if (detail.payments.isNotEmpty) const SizedBox(height: 20),
          Text(
            'Settled Purchases (${detail.settledShares.length})',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < detail.settledShares.length; i++) ...[
            _SettledShareCard(
              share: detail.settledShares[i],
              currency: currency,
              onTap: () => context.push(
                '/purchases/${detail.settledShares[i].purchaseId}',
              ),
            ),
            if (i < detail.settledShares.length - 1) const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _FriendHeroCard extends StatelessWidget {
  const _FriendHeroCard({required this.summary, required this.currency});

  final FriendSummary summary;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final friend = summary.friend;
    final avatarTint = avatarColorFromValue(friend.avatarColor);
    final isSettled = summary.isSettled;
    final avgLabel = summary.avgPaybackDays != null
        ? DateHelpers.paybackDurationLabel(summary.avgPaybackDays!)
        : '—';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: -46,
            left: -34,
            child: IgnorePointer(
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      avatarTint.withValues(alpha: isDark ? 0.24 : 0.16),
                      avatarTint.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FriendAvatar(
                      name: friend.name,
                      colorValue: friend.avatarColor,
                      emoji: friend.emoji,
                      radius: 30,
                      showBorder: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            friend.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (friend.handle != null &&
                              friend.handle!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              friend.handle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          if (friend.note != null &&
                              friend.note!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest
                                    .withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                friend.note!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontSize: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isSettled
                        ? scheme.primaryContainer.withValues(alpha: 0.38)
                        : (summary.hasOverdue
                              ? PayBackColors.rose.withValues(
                                  alpha: isDark ? 0.16 : 0.09,
                                )
                              : scheme.primaryContainer.withValues(
                                  alpha: 0.48,
                                )),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSettled
                          ? scheme.primary.withValues(alpha: 0.20)
                          : (summary.hasOverdue
                                ? PayBackColors.rose.withValues(alpha: 0.28)
                                : scheme.primary.withValues(alpha: 0.22)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSettled
                                  ? 'Current Balance'
                                  : 'Currently Owes You',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: AnimatedMoneyText(
                                summary.totalOwedMinor,
                                currency: currency,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: isSettled
                                          ? scheme.onSurface
                                          : (summary.hasOverdue
                                                ? PayBackColors.rose
                                                : scheme.primary),
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isSettled)
                        const StatusBadge(
                          label: 'All Settled',
                          tone: BadgeTone.emerald,
                          icon: Icons.check_rounded,
                        )
                      else if (summary.hasOverdue)
                        const StatusBadge(
                          label: 'Overdue',
                          tone: BadgeTone.rose,
                          icon: Icons.schedule_rounded,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _CompactStatTile(
                        icon: Icons.south_west_rounded,
                        iconColor: scheme.primary,
                        label: 'Paid',
                        valueWidget: AnimatedMoneyText(
                          summary.totalPaidLifetimeMinor,
                          currency: currency,
                          compactZeroDecimals: true,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CompactStatTile(
                        icon: Icons.bolt_rounded,
                        iconColor: PayBackColors.amber,
                        label: 'Avg. time',
                        valueWidget: Text(
                          avgLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CompactStatTile(
                        icon: Icons.receipt_long_outlined,
                        iconColor: PayBackColors.sky,
                        label: 'Unpaid',
                        valueWidget: Text(
                          '${summary.unpaidSharesCount}',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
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
    );
  }
}

class _CompactStatTile extends StatelessWidget {
  const _CompactStatTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.valueWidget,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Widget valueWidget;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: iconColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 10.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: valueWidget),
        ],
      ),
    );
  }
}

class _ReminderPreviewSheet extends StatelessWidget {
  const _ReminderPreviewSheet({
    required this.friend,
    required this.message,
    required this.hasPaymentDetails,
    required this.onCopy,
    required this.onShare,
  });

  final Friend friend;
  final String message;
  final bool hasPaymentDetails;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outline,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                FriendAvatar(
                  name: friend.name,
                  colorValue: friend.avatarColor,
                  emoji: friend.emoji,
                  radius: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reminder Preview',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Ready to send to ${friend.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? PayBackColors.emeraldSoftDark.withValues(alpha: 0.42)
                    : PayBackColors.emeraldSoftLight.withValues(alpha: 0.55),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(6),
                  bottomRight: Radius.circular(20),
                ),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.done_all_rounded,
                        size: 14,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Formatted for chat apps',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 11,
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!hasPaymentDetails) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tips_and_updates_outlined,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Add your BLIK or bank details in Settings to include them automatically.',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onCopy,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy Text'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onShare,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UnpaidShareCard extends StatelessWidget {
  const _UnpaidShareCard({
    required this.share,
    required this.currency,
    required this.onTap,
    required this.onMarkPaid,
    required this.onPartial,
  });

  final ShareDetail share;
  final CurrencyConfig currency;
  final VoidCallback onTap;
  final VoidCallback onMarkPaid;
  final VoidCallback onPartial;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final category = share.purchaseCategory ?? PurchaseCategory.other;
    final isOverdue = DateHelpers.isOverdue(share.purchaseDueDate);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: category.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(category.icon, color: category.color, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          share.purchaseTitle ?? 'Shared purchase',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              share.purchaseDate != null
                                  ? DateHelpers.relativeDayLabel(
                                      share.purchaseDate!,
                                    )
                                  : 'Unknown date',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (isOverdue)
                              const StatusBadge(
                                label: 'Overdue',
                                tone: BadgeTone.rose,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 128),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        MoneyText(
                          share.remainingMinor,
                          currency: currency,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: isOverdue
                                    ? PayBackColors.rose
                                    : scheme.primary,
                              ),
                        ),
                        if (share.isPartial)
                          Text(
                            '${MoneyFormatter.format(share.paidMinor, currency)} / ${MoneyFormatter.format(share.shareMinor, currency)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontSize: 11),
                          )
                        else
                          Text(
                            'remaining',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (share.isPartial) ...[
                const SizedBox(height: 10),
                CollectionProgressBar(
                  progress: share.progress,
                  height: 6,
                  isOverdue: isOverdue,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: onMarkPaid,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('Mark Paid'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onPartial,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: const Text('Partial'),
                    ),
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

class _PaymentTimelineTile extends StatelessWidget {
  const _PaymentTimelineTile({
    required this.payment,
    required this.currency,
    required this.onUndo,
    this.onTap,
  });

  final PaymentRecord payment;
  final CurrencyConfig currency;
  final VoidCallback onUndo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(payment.method.icon, color: scheme.primary, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      MoneyText(
                        payment.amountMinor,
                        currency: currency,
                        showSign: true,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      StatusBadge(
                        label: payment.method.label,
                        tone: BadgeTone.neutral,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    payment.purchaseTitle ?? 'Shared purchase',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateHelpers.shortDate(payment.paidAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (payment.note != null && payment.note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      payment.note!,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontStyle: FontStyle.italic),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Undo payment',
              visualDensity: VisualDensity.compact,
              onPressed: onUndo,
              icon: Icon(
                Icons.undo_rounded,
                size: 19,
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettledShareCard extends StatelessWidget {
  const _SettledShareCard({
    required this.share,
    required this.currency,
    required this.onTap,
  });

  final ShareDetail share;
  final CurrencyConfig currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = share.purchaseCategory ?? PurchaseCategory.other;
    final settledDate = share.settledAt ?? share.purchaseDate;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(category.icon, color: category.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      share.purchaseTitle ?? 'Shared purchase',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      settledDate != null
                          ? 'Settled ${DateHelpers.shortDate(settledDate)}'
                          : 'Settled',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    MoneyText(
                      share.shareMinor,
                      currency: currency,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const StatusBadge(
                      label: 'Settled',
                      tone: BadgeTone.emerald,
                      icon: Icons.check_rounded,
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
