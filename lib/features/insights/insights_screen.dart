import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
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
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/status_badge.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insightsAsync = ref.watch(insightsProvider);
    final currency = ref.watch(currencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights & Stats'),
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
      body: insightsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error loading insights: $e')),
        data: (insights) {
          if (insights.totalPurchasesCount == 0) {
            return AdaptivePageBody(
              child: EmptyState(
                icon: Icons.insights_rounded,
                title: 'No stats yet',
                subtitle:
                    'Track a few group purchases and repayments to see your recovery rate, monthly cashflow, category breakdown, and friend payback speed.',
                actionLabel: 'Add First Purchase',
                onAction: () => context.push('/purchases/new'),
                secondaryActionLabel: 'Load Demo Data',
                onSecondaryAction: () async {
                  final hasFriends =
                      (ref.read(friendsProvider).value ?? const []).isNotEmpty;
                  final hasSquads =
                      (ref.read(squadsProvider).value ?? const []).isNotEmpty;
                  if (hasFriends || hasSquads) {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Replace existing data?'),
                        content: const Text(
                          'Loading demo data will replace your existing friends and squads with sample records.',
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
                },
              ),
            );
          }

          return AdaptivePageBody(
            maxWidth: 760,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _RecoveryRingHeroCard(
                  insights: insights,
                  currency: currency,
                ),
                const SizedBox(height: 14),
                _KpiGrid(insights: insights, currency: currency),
                const SizedBox(height: 24),
                const SectionHeader(
                  title: 'Monthly Cashflow',
                  subtitle: 'Friends\' shares fronted vs. collected back (6 months)',
                ),
                const SizedBox(height: 10),
                _MonthlyCashflowCard(
                  months: insights.monthlyCashflow,
                  currency: currency,
                ),
                if (insights.categoryBreakdowns.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const SectionHeader(
                    title: 'Spending by Category',
                    subtitle: 'Total group purchases fronted',
                  ),
                  const SizedBox(height: 10),
                  _CategoryBreakdownCard(
                    breakdowns: insights.categoryBreakdowns,
                    totalMinor: insights.totalFrontedLifetimeMinor,
                    currency: currency,
                  ),
                ],
                if (insights.friendStats.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const SectionHeader(
                    title: 'Payback Speed Leaderboard',
                    subtitle: 'Fastest friends ranked by average settle time',
                  ),
                  const SizedBox(height: 10),
                  _PaybackLeaderboardCard(
                    stats: insights.friendStats,
                    currency: currency,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RecoveryRingHeroCard extends StatelessWidget {
  const _RecoveryRingHeroCard({
    required this.insights,
    required this.currency,
  });

  final InsightsData insights;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final pct = (insights.recoveryRate * 100).round().clamp(0, 100);
    final trackColor = isDark
        ? PayBackColors.darkSurfaceVariant
        : PayBackColors.lightSurfaceVariant;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              height: 84,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: insights.recoveryRate),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, animatedValue, _) {
                  return CustomPaint(
                    painter: _RingPainter(
                      progress: animatedValue,
                      trackColor: trackColor,
                      startColor: PayBackColors.emeraldBright,
                      endColor: PayBackColors.emeraldDeep,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$pct%',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          Text(
                            'back',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overall Recovery',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'You have collected back $pct% of your friends\' shares across ${insights.totalPurchasesCount} ${insights.totalPurchasesCount == 1 ? 'purchase' : 'purchases'}.',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      _MiniMetricChip(
                        label: 'Collected',
                        minor: insights.totalRecoveredMinor,
                        currency: currency,
                        color: scheme.primary,
                      ),
                      _MiniMetricChip(
                        label: 'Pending',
                        minor: insights.totalOwedToMeMinor,
                        currency: currency,
                        color: insights.totalOwedToMeMinor > 0
                            ? PayBackColors.amber
                            : scheme.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniMetricChip extends StatelessWidget {
  const _MiniMetricChip({
    required this.label,
    required this.minor,
    required this.currency,
    required this.color,
  });

  final String label;
  final int minor;
  final CurrencyConfig currency;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
          ),
          MoneyText(
            minor,
            currency: currency,
            compactZeroDecimals: true,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
  });

  final double progress;
  final Color trackColor;
  final Color startColor;
  final Color endColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped <= 0) return;

    final sweep = 2 * math.pi * clamped;
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [startColor, endColor, startColor],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor;
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({
    required this.insights,
    required this.currency,
  });

  final InsightsData insights;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final avgLabel = insights.overallAvgPaybackDays != null
        ? DateHelpers.paybackDurationLabel(insights.overallAvgPaybackDays!)
        : '—';

    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Total Fronted',
            icon: Icons.account_balance_wallet_outlined,
            iconColor: PayBackColors.sky,
            valueWidget: AnimatedMoneyText(
              insights.totalFrontedLifetimeMinor,
              currency: currency,
              compactZeroDecimals: true,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            caption: '${insights.activePurchasesCount} active right now',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            label: 'Avg Payback',
            icon: Icons.speed_rounded,
            iconColor: const Color(0xFF7C3AED),
            valueWidget: Text(
              avgLabel,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            caption: 'across settled shares',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.valueWidget,
    required this.caption,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final Widget valueWidget;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: iconColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            valueWidget,
            const SizedBox(height: 3),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyCashflowCard extends StatelessWidget {
  const _MonthlyCashflowCard({
    required this.months,
    required this.currency,
  });

  final List<MonthlyCashflow> months;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final frontedColor =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    const collectedColor = PayBackColors.emeraldBright;

    final maxVal = months.fold<int>(0, (m, item) {
      final localMax = item.frontedMinor > item.collectedMinor
          ? item.frontedMinor
          : item.collectedMinor;
      return localMax > m ? localMax : m;
    });
    final maxY = maxVal <= 0 ? 100.0 : (maxVal / 100.0) * 1.25;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _LegendDot(color: frontedColor, label: 'Fronted for friends'),
                  const _LegendDot(
                    color: collectedColor,
                    label: 'Collected back',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 205,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      tooltipBorderRadius: BorderRadius.circular(10),
                      getTooltipColor: (_) => isDark
                          ? PayBackColors.darkSurfaceVariant
                          : PayBackColors.lightTextPrimary,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final item = months[group.x.toInt()];
                        final isFronted = rodIndex == 0;
                        final amountMinor =
                            isFronted ? item.frontedMinor : item.collectedMinor;
                        return BarTooltipItem(
                          '${isFronted ? 'Fronted' : 'Collected'}\n'
                          '${MoneyFormatter.format(amountMinor, currency, compactZeroDecimals: true)}',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxY / 4,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.45),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.max) return const SizedBox.shrink();
                          return Text(
                            value >= 1000
                                ? '${(value / 1000).toStringAsFixed(1)}k'
                                : value.toInt().toString(),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                    ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, _) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= months.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              DateHelpers.monthShort(months[idx].month),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: months[i].frontedMinor / 100.0,
                            color: frontedColor,
                            width: 12,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                          BarChartRodData(
                            toY: months[i].collectedMinor / 100.0,
                            gradient: const LinearGradient(
                              colors: [
                                PayBackColors.emerald,
                                PayBackColors.emeraldBright,
                              ],
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                            ),
                            width: 12,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  const _CategoryBreakdownCard({
    required this.breakdowns,
    required this.totalMinor,
    required this.currency,
  });

  final List<CategoryBreakdown> breakdowns;
  final int totalMinor;
  final CurrencyConfig currency;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark
        ? PayBackColors.darkSurfaceVariant
        : PayBackColors.lightSurfaceVariant;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (var i = 0; i < breakdowns.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              Builder(
                builder: (context) {
                  final item = breakdowns[i];
                  final pct = totalMinor <= 0
                      ? 0.0
                      : (item.totalMinor / totalMinor).clamp(0.0, 1.0);
                  return Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: item.category.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              item.category.icon,
                              size: 18,
                              color: item.category.color,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.category.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  '${item.purchaseCount} ${item.purchaseCount == 1 ? 'purchase' : 'purchases'} · ${(pct * 100).round()}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          MoneyText(
                            item.totalMinor,
                            currency: currency,
                            compactZeroDecimals: true,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: pct),
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                          builder: (_, val, _) => LinearProgressIndicator(
                            value: val,
                            minHeight: 7,
                            backgroundColor: trackColor,
                            color: item.category.color,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaybackLeaderboardCard extends StatelessWidget {
  const _PaybackLeaderboardCard({
    required this.stats,
    required this.currency,
  });

  final List<FriendPaybackStat> stats;
  final CurrencyConfig currency;

  String? _medalForRank(int index, double? avgDays) {
    if (avgDays == null) return null;
    return switch (index) {
      0 => '🥇',
      1 => '🥈',
      2 => '🥉',
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Builder(
              builder: (context) {
                final stat = stats[i];
                final medal = _medalForRank(i, stat.avgPaybackDays);
                final speedLabel = stat.avgPaybackDays != null
                    ? DateHelpers.paybackDurationLabel(stat.avgPaybackDays!)
                    : 'Pending';
                final tone = stat.avgPaybackDays == null
                    ? BadgeTone.neutral
                    : stat.avgPaybackDays! <= 3
                        ? BadgeTone.emerald
                        : stat.avgPaybackDays! <= 7
                            ? BadgeTone.sky
                            : BadgeTone.amber;

                return ListTile(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    context.push('/friends/${stat.friend.id}');
                  },
                  leading: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FriendAvatar(
                        name: stat.friend.name,
                        colorValue: stat.friend.avatarColor,
                        emoji: stat.friend.emoji,
                        radius: 21,
                      ),
                      if (medal != null)
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Text(
                            medal,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                    ],
                  ),
                  title: Text(
                    stat.friend.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${stat.settledCount} settled · '
                    '${MoneyFormatter.format(stat.totalPaidMinor, currency, compactZeroDecimals: true)} back',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: StatusBadge(label: speedLabel, tone: tone),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
