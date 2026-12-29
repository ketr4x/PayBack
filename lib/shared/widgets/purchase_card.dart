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
            : purchase.status == PurchaseStatus.partial
                ? StatusBadge(
                    label:
                        '${purchase.settledFriendCount}/${purchase.totalFriendCount} paid',
                    tone: BadgeTone.sky,
                  )
                : StatusBadge(
                    label: '0/${purchase.totalFriendCount} paid',
                    tone: BadgeTone.amber,
                  );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          cat.color.withValues(alpha: 0.20),
                          cat.color.withValues(alpha: 0.10),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: cat.color.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          purchase.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${DateHelpers.relativeDayLabel(purchase.purchaseDate)}'
                                '${purchase.location != null ? ' · ${purchase.location}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            if (purchase.splitMode != SplitMode.equal) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  purchase.splitMode.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      MoneyText(
                        isSettled ? purchase.totalMinor : purchase.remainingMinor,
                        currency: currency,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: isSettled
                                  ? scheme.onSurface
                                  : (isOverdue
                                      ? PayBackColors.rose
                                      : scheme.primary),
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSettled ? 'total' : 'left to collect',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CollectionProgressBar(
                progress: purchase.collectionProgress,
                isOverdue: isOverdue,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _OverlappingAvatars(
                    shares: purchase.shares,
                    cutoutColor: cardColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      purchase.totalOwedByFriendsMinor > 0
                          ? _collectedSummary(purchase, currency)
                          : 'No friends assigned',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  badge,
                ],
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
  const _OverlappingAvatars({
    required this.shares,
    required this.cutoutColor,
  });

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
    final totalWidth = (visible.length - 1) * overlap +
        outerSize +
        (extra > 0 ? overlap : 0);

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
