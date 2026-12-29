import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/money_formatter.dart';
import '../../core/utils/reminder_formatter.dart';
import '../../core/utils/split_calculator.dart';
import '../../data/models/domain_models.dart';
import '../../data/repositories/payback_repository.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/payment_sheet.dart';
import '../../shared/widgets/progress_bar.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/status_badge.dart';

class PurchaseDetailScreen extends ConsumerWidget {
  const PurchaseDetailScreen({super.key, required this.purchaseId});
  final String purchaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(purchaseByIdProvider(purchaseId));
    final currency = ref.watch(currencyProvider);
    final settings = ref.watch(settingsProvider);
    final repo = ref.watch(repositoryProvider);
    final p = data.value;
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: data.isLoading
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.receipt_long,
                title: data.hasError
                    ? 'Couldn’t load purchase'
                    : 'Purchase unavailable',
                subtitle: 'Return to your purchases and try again.',
              ),
      );
    }
    final names = {
      kSelfParticipantId: 'Me',
      for (final s in p.shares) s.friend.id: s.friend.name,
    };
    final unpaid = p.shares.where((s) => s.remainingMinor > 0).toList();
    Future<void> settleAll() => _run(context, () async {
      final db = ref.read(databaseProvider);
      if (!await _confirm(
        context,
        'Mark All Paid',
        'Record ${MoneyFormatter.format(p.remainingMinor, currency)} in remaining payments for ${unpaid.length} friends? Each payment can be undone in Payment History.',
        destructive: false,
      )) {
        return;
      }
      await db.transaction(() async {
        for (final share in unpaid) {
          await repo.markSharePaid(shareId: share.id);
        }
      });
      HapticFeedback.mediumImpact();
      if (context.mounted) _notify(context, 'All remaining balances paid');
    });
    final history = p.allPayments;
    final summary = ReminderFormatter.formatPurchaseSummary(
      purchaseTitle: p.title,
      date: p.purchaseDate,
      totalMinor: p.totalMinor,
      myShareMinor: p.myShareMinor,
      currency: currency,
      paymentDetails: settings.paymentDetails,
      shares: [
        for (final s in p.shares)
          PurchaseShareLine(
            friendName: s.friend.name,
            shareMinor: s.shareMinor,
            paidMinor: s.paidMinor,
          ),
      ],
    );
    Future<void> copy() => _run(context, () async {
      HapticFeedback.selectionClick();
      await Clipboard.setData(ClipboardData(text: summary));
      if (context.mounted) _notify(context, 'Group summary copied');
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchase'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: () => context.push('/purchases/$purchaseId/edit'),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Copy summary',
            onPressed: copy,
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: 'Delete purchase',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _run(context, () async {
              if (!await _confirm(
                context,
                'Delete purchase',
                '“${p.title}” and its payment history will be permanently deleted.',
              )) {
                return;
              }
              await repo.deletePurchase(purchaseId);
              if (context.mounted) {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/purchases');
                }
              }
            }),
          ),
        ],
      ),
      body: SafeArea(
        child: AdaptivePageBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              _overview(context, p, currency),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: copy,
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy Group Summary'),
                  ),
                  Builder(
                    builder: (anchor) => OutlinedButton.icon(
                      onPressed: () => _run(context, () async {
                        final box = anchor.findRenderObject() as RenderBox;
                        await SharePlus.instance.share(
                          ShareParams(
                            text: summary,
                            sharePositionOrigin:
                                box.localToGlobal(Offset.zero) & box.size,
                          ),
                        );
                      }),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Share'),
                    ),
                  ),
                ],
              ),
              if (p.items.isNotEmpty) ...[
                _heading('Receipt Items'),
                Card(
                  child: Column(
                    children: [
                      for (final item in p.items)
                        ListTile(
                          title: Text(item.name),
                          subtitle: Text(
                            item.assigneeIds
                                .map((id) => names[id] ?? 'Unknown friend')
                                .join(', '),
                          ),
                          trailing: MoneyText(
                            item.amountMinor,
                            currency: currency,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 10),
                child: Row(
                  spacing: 8,
                  children: [
                    const Expanded(
                      child: SectionHeader(title: 'Friends Breakdown'),
                    ),
                    if (unpaid.length >= 2)
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .primary,
                          backgroundColor: PayBackColors.emerald.withValues(
                            alpha: .13,
                          ),
                        ),
                        onPressed: settleAll,
                        child: const Text('Mark All Paid'),
                      ),
                  ],
                ),
              ),
              for (final s in p.shares)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _shareCard(context, s, currency, repo),
                ),
              if (history.isNotEmpty) ...[
                _heading('Payment History'),
                Card(
                  child: Column(
                    children: [
                      for (final payment in history.reversed)
                        ListTile(
                          leading: Icon(payment.method.icon),
                          title: Text(
                            names[payment.friendId] ?? 'Unknown friend',
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${payment.method.label} · ${DateHelpers.shortDate(payment.paidAt)}',
                              ),
                              if (payment.note case final note?) Text(note),
                              MoneyText(
                                payment.amountMinor,
                                currency: currency,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'Undo payment',
                            icon: const Icon(Icons.undo_rounded),
                            onPressed: () => _run(context, () async {
                              if (await _confirm(
                                context,
                                'Undo payment',
                                'Remove this ${MoneyFormatter.format(payment.amountMinor, currency)} payment from the history?',
                              )) {
                                await repo.deletePayment(payment.id);
                              }
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: SectionHeader(title: title),
  );

  Widget _overview(
    BuildContext context,
    PurchaseDetail p,
    CurrencyConfig currency,
  ) {
    final theme = Theme.of(context);
    final cat = p.category;
    final scheme = theme.colorScheme;
    Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          Flexible(child: Text(text, style: theme.textTheme.labelMedium)),
        ],
      ),
    );
    Widget metric(String label, int value) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          spacing: 6,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: theme.textTheme.labelMedium),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: MoneyText(
                value,
                currency: currency,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  cat.color.withValues(alpha: .25),
                  cat.color.withValues(alpha: .05),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: scheme.surface,
                      child: Icon(cat.icon, color: cat.color, size: 30),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(cat.label, style: theme.textTheme.labelLarge),
                          Text(p.title, style: theme.textTheme.titleLarge),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    chip(
                      Icons.calendar_today_outlined,
                      DateHelpers.shortDate(p.purchaseDate),
                    ),
                    if (p.location case final location?)
                      chip(Icons.place_outlined, location),
                    if (p.dueDate case final due?)
                      chip(
                        Icons.event_outlined,
                        'Due ${DateHelpers.shortDate(due)}',
                      ),
                    if (p.isOverdue)
                      const StatusBadge(label: 'Overdue', tone: BadgeTone.rose),
                  ],
                ),
                if (p.notes case final notes?)
                  Text(notes, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (p.isFullySettled)
                  Container(
                    decoration: BoxDecoration(
                      color: PayBackColors.emerald.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 8,
                      children: [
                        Icon(Icons.check_circle_rounded, color: scheme.primary),
                        Flexible(
                          child: Text(
                            'All Settled!',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      Text(
                        'Remaining to collect',
                        style: theme.textTheme.labelLarge,
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedMoneyText(
                          p.remainingMinor,
                          currency: currency,
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                Row(
                  spacing: 6,
                  children: [
                    metric('Total Fronted', p.totalMinor),
                    metric('Your Share', p.myShareMinor),
                    metric('Collected', p.totalCollectedMinor),
                  ],
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        '${p.settledFriendCount} of ${p.totalFriendCount} friends settled',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      '${(100 * p.collectionProgress).floor()}%',
                      style: theme.textTheme.labelLarge,
                    ),
                  ],
                ),
                CollectionProgressBar(
                  progress: p.collectionProgress,
                  isOverdue: p.isOverdue,
                  height: 8,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _shareCard(
    BuildContext context,
    ShareDetail s,
    CurrencyConfig currency,
    PaybackRepository repo,
  ) {
    final f = s.friend;
    final theme = Theme.of(context);
    Future<void> pay({required bool custom}) => _run(context, () async {
      final String? id;
      if (custom) {
        final result = await showRecordPaymentSheet(
          context,
          title: 'Record payment',
          prefillFullAmount: false,
          subtitle: f.name,
          remainingMinor: s.remainingMinor,
          currency: currency,
        );
        if (result == null) return;
        id = await repo.recordPayment(
          shareId: s.id,
          amountMinor: result.amountMinor,
          method: result.method,
          note: result.note,
          paidAt: result.paidAt,
        );
      } else {
        id = await repo.markSharePaid(shareId: s.id);
      }
      if (id != null && context.mounted) {
        HapticFeedback.mediumImpact();
        _notify(
          context,
          'Payment recorded for ${f.name}',
          undo: () => _run(context, () => repo.deletePayment(id!)),
        );
      }
    });
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => context.push('/friends/${f.id}'),
                    child: Row(
                      children: [
                        FriendAvatar(
                          name: f.name,
                          colorValue: f.avatarColor,
                          emoji: f.emoji,
                          radius: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            f.name,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                switch (s.status) {
                  ShareStatus.settled => const StatusBadge(
                    label: 'Settled',
                    tone: BadgeTone.emerald,
                    icon: Icons.check_circle_outline,
                  ),
                  ShareStatus.partial => const StatusBadge(
                    label: 'Partial',
                    tone: BadgeTone.sky,
                  ),
                  ShareStatus.unpaid => const StatusBadge(
                    label: 'Unpaid',
                    tone: BadgeTone.amber,
                  ),
                },
                if (s.isSettled && s.paidMinor > 0)
                  IconButton(
                    tooltip: 'Mark Unpaid',
                    icon: const Icon(Icons.undo),
                    onPressed: () => _run(context, () async {
                      if (await _confirm(
                        context,
                        'Mark Unpaid',
                        'Remove all payments from ${f.name} for this purchase?',
                      )) {
                        await repo.markShareUnpaid(s.id);
                      }
                    }),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final (label, value) in [
                  ('Share', s.shareMinor),
                  ('Paid', s.paidMinor),
                  ('Remaining', s.remainingMinor),
                ])
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.bodySmall),
                      MoneyText(
                        value,
                        currency: currency,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: label == 'Remaining'
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: label == 'Paid'
                              ? theme.colorScheme.primary
                              : null,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (s.isPartial)
              CollectionProgressBar(progress: s.progress, height: 5),
            if (!s.isSettled)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => pay(custom: false),
                    child: const Text('Mark Paid'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => pay(custom: true),
                    child: const Text('Enter Amount'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirm(
  BuildContext context,
  String action,
  String body, {
  bool destructive = true,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action?'),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              action,
              style: destructive
                  ? TextStyle(color: Theme.of(ctx).colorScheme.error)
                  : null,
            ),
          ),
        ],
      ),
    ) ??
    false;

void _notify(BuildContext context, String message, {VoidCallback? undo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: undo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
}

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (_) {
    if (context.mounted) {
      _notify(context, 'Couldn’t complete that action. Please try again.');
    }
  }
}
