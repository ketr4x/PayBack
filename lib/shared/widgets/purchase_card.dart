import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/money_formatter.dart';
import '../../core/utils/split_calculator.dart';
import '../../data/models/domain_models.dart';
import 'friend_avatar.dart';
import 'money_text.dart';
import 'progress_bar.dart';
import 'status_badge.dart';

class PurchaseCard extends StatelessWidget {
  const PurchaseCard({
    super.key,
    required this.purchase,
    required this.currency,
    required this.onTap,
  });

  final PurchaseDetail purchase;
  final CurrencyConfig currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cardColor = Theme.of(context).cardTheme.color ?? scheme.surface;
    final cat = purchase.category;
    final isSettled = purchase.isFullySettled;
    final isOverdue = purchase.isOverdue;

    final text = Theme.of(context).textTheme;
    final badge = isSettled
        ? const StatusBadge(
            label: 'Settled',
            tone: BadgeTone.emerald,
            icon: Icons.check_rounded,
          )
        : isOverdue
        ? const StatusBadge(
            label: 'Overdue',
            tone: BadgeTone.rose,
            icon: Icons.schedule_rounded,
          )
        : StatusBadge(
            label:
                '${purchase.settledFriendCount}/${purchase.totalFriendCount} paid',
            tone: purchase.status == PurchaseStatus.partial
                ? BadgeTone.sky
                : BadgeTone.amber,
          );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: cat.color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 22),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          purchase.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            DateHelpers.relativeDayLabel(purchase.purchaseDate),
                            if (purchase.splitMode != SplitMode.equal)
                              purchase.splitMode.label,
                            ?purchase.location,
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
                progress: purchase.collectionProgress,
                isOverdue: isOverdue,
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                spacing: 8,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _OverlappingAvatars(
                        shares: purchase.shares,
                        cutoutColor: cardColor,
                      ),
                      badge,
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        MoneyText(
                          isSettled
                              ? purchase.totalMinor
                              : purchase.remainingMinor,
                          currency: currency,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: isSettled
                                ? scheme.onSurface
                                : isOverdue
                                ? PayBackColors.rose
                                : scheme.primary,
                          ),
                        ),
                        Text(
                          isSettled ? 'total' : 'left to collect',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (purchase.totalOwedByFriendsMinor > 0)
                Text(
                  _collectedSummary(purchase, currency),
                  style: text.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _collectedSummary(PurchaseDetail p, CurrencyConfig c) {
    final collected = MoneyFormatter.format(
      p.totalCollectedMinor,
      c,
      compactZeroDecimals: true,
    );
    final expected = MoneyFormatter.format(
      p.totalOwedByFriendsMinor,
      c,
      compactZeroDecimals: true,
    );
    return '$collected of $expected back';
  }
}

class _OverlappingAvatars extends StatelessWidget {
  const _OverlappingAvatars({required this.shares, required this.cutoutColor});

  final List<ShareDetail> shares;
  final Color cutoutColor;

  @override
  Widget build(BuildContext context) {
    final visible = shares.take(4).toList();
    final extra = shares.length - visible.length;
    if (visible.isEmpty) return const SizedBox.shrink();

    const radius = 12.0;
    const outerSize = radius * 2 + 3.6;
    const overlap = 18.0;
    final totalWidth =
        (visible.length - 1) * overlap + outerSize + (extra > 0 ? overlap : 0);

    return SizedBox(
      width: totalWidth,
      height: outerSize,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * overlap,
              child: Opacity(
                opacity: visible[i].isSettled ? 0.55 : 1.0,
                child: FriendAvatar(
                  name: visible[i].friend.name,
                  colorValue: visible[i].friend.avatarColor,
                  emoji: visible[i].friend.emoji,
                  radius: radius,
                  cutoutColor: cutoutColor,
                ),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * overlap,
              child: Container(
                width: outerSize,
                height: outerSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: Border.all(color: cutoutColor, width: 1.8),
                ),
                alignment: Alignment.center,
                child: Text(
                  '+$extra',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
