import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../core/constants/currencies.dart';
import '../../core/constants/payment_methods.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/split_calculator.dart';
import '../database/app_database.dart';

enum ShareStatus {
  unpaid,
  partial,
  settled,
}

enum PurchaseStatus {
  pending,
  partial,
  settled,
}

class AppSettingsData {
  const AppSettingsData({
    this.currencyCode = 'PLN',
    this.themeMode = ThemeMode.system,
    this.paymentDetails = '',
    this.defaultIncludeSelf = true,
    this.onboardingDismissed = false,
  });

  final String currencyCode;
  final ThemeMode themeMode;
  final String paymentDetails;
  final bool defaultIncludeSelf;
  final bool onboardingDismissed;

  CurrencyConfig get currency => CurrencyConfig.fromCode(currencyCode);

  AppSettingsData copyWith({
    String? currencyCode,
    ThemeMode? themeMode,
    String? paymentDetails,
    bool? defaultIncludeSelf,
    bool? onboardingDismissed,
  }) {
    return AppSettingsData(
      currencyCode: currencyCode ?? this.currencyCode,
      themeMode: themeMode ?? this.themeMode,
      paymentDetails: paymentDetails ?? this.paymentDetails,
      defaultIncludeSelf: defaultIncludeSelf ?? this.defaultIncludeSelf,
      onboardingDismissed: onboardingDismissed ?? this.onboardingDismissed,
    );
  }
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.shareId,
    required this.friendId,
    required this.amountMinor,
    required this.method,
    required this.paidAt,
    this.note,
    this.batchId,
    this.purchaseTitle,
    this.purchaseId,
  });

  final String id;
  final String shareId;
  final String friendId;
  final int amountMinor;
  final PaymentMethod method;
  final DateTime paidAt;
  final String? note;
  final String? batchId;
  final String? purchaseTitle;
  final String? purchaseId;
}

class PurchaseItemModel {
  const PurchaseItemModel({
    required this.id,
    required this.name,
    required this.amountMinor,
    required this.assigneeIds,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final int amountMinor;
  final List<String> assigneeIds;
  final int sortOrder;
}

class ShareDetail {
  const ShareDetail({
    required this.id,
    required this.purchaseId,
    required this.friend,
    required this.shareMinor,
    required this.paidMinor,
    required this.payments,
    this.weight,
    this.settledAt,
    this.purchaseTitle,
    this.purchaseDate,
    this.purchaseCreatedAt,
    this.purchaseDueDate,
    this.purchaseCategory,
  });

  final String id;
  final String purchaseId;
  final Friend friend;
  final int shareMinor;
  final int paidMinor;
  final List<PaymentRecord> payments;
  final double? weight;
  final DateTime? settledAt;
  final String? purchaseTitle;
  final DateTime? purchaseDate;
  final DateTime? purchaseCreatedAt;
  final DateTime? purchaseDueDate;
  final PurchaseCategory? purchaseCategory;

  int get remainingMinor => (shareMinor - paidMinor).clamp(0, shareMinor);
  bool get isSettled => remainingMinor == 0;
  bool get isPartial => paidMinor > 0 && remainingMinor > 0;
  double get progress =>
      shareMinor <= 0 ? 1.0 : (paidMinor / shareMinor).clamp(0.0, 1.0);

  ShareStatus get status {
    if (isSettled) return ShareStatus.settled;
    if (isPartial) return ShareStatus.partial;
    return ShareStatus.unpaid;
  }
}

class PurchaseDetail {
  const PurchaseDetail({
    required this.id,
    required this.title,
    required this.totalMinor,
    required this.myShareMinor,
    this.myWeight,
    required this.includeSelf,
    required this.category,
    required this.splitMode,
    required this.purchaseDate,
    required this.createdAt,
    required this.shares,
    required this.items,
    this.dueDate,
    this.location,
    this.notes,
  });

  final String id;
  final String title;
  final int totalMinor;
  final int myShareMinor;
  final double? myWeight;
  final bool includeSelf;
  final PurchaseCategory category;
  final SplitMode splitMode;
  final DateTime purchaseDate;
  final DateTime? dueDate;
  final String? location;
  final String? notes;
  final DateTime createdAt;
  final List<ShareDetail> shares;
  final List<PurchaseItemModel> items;

  int get totalOwedByFriendsMinor =>
      shares.fold(0, (sum, s) => sum + s.shareMinor);

  int get totalCollectedMinor =>
      shares.fold(0, (sum, s) => sum + s.paidMinor);

  int get remainingMinor =>
      shares.fold(0, (sum, s) => sum + s.remainingMinor);

  int get settledFriendCount => shares.where((s) => s.isSettled).length;

  int get totalFriendCount => shares.length;

  bool get isFullySettled => remainingMinor == 0;

  bool get isOverdue =>
      !isFullySettled && DateHelpers.isOverdue(dueDate);

  double get collectionProgress {
    final expected = totalOwedByFriendsMinor;
    if (expected <= 0) return 1.0;
    return (totalCollectedMinor / expected).clamp(0.0, 1.0);
  }

  PurchaseStatus get status {
    if (isFullySettled) return PurchaseStatus.settled;
    if (totalCollectedMinor > 0) return PurchaseStatus.partial;
    return PurchaseStatus.pending;
  }

  List<PaymentRecord> get allPayments {
    final list = shares.expand((s) => s.payments).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return list;
  }
}

class FriendSummary {
  const FriendSummary({
    required this.friend,
    required this.totalOwedMinor,
    required this.totalPaidLifetimeMinor,
    required this.unpaidSharesCount,
    required this.totalSharesCount,
    this.oldestUnpaidDate,
    this.avgPaybackDays,
    this.hasOverdue = false,
  });

  final Friend friend;
  final int totalOwedMinor;
  final int totalPaidLifetimeMinor;
  final int unpaidSharesCount;
  final int totalSharesCount;
  final DateTime? oldestUnpaidDate;
  final double? avgPaybackDays;
  final bool hasOverdue;

  bool get isSettled => totalOwedMinor == 0;
}

class FriendDetailData {
  const FriendDetailData({
    required this.summary,
    required this.unpaidShares,
    required this.settledShares,
    required this.payments,
  });

  final FriendSummary summary;
  final List<ShareDetail> unpaidShares;
  final List<ShareDetail> settledShares;
  final List<PaymentRecord> payments;
}

class SquadWithMembers {
  const SquadWithMembers({
    required this.squad,
    required this.members,
  });

  final Squad squad;
  final List<Friend> members;
}

class MonthlyCashflow {
  const MonthlyCashflow({
    required this.month,
    required this.frontedMinor,
    required this.collectedMinor,
  });

  final DateTime month;
  final int frontedMinor;
  final int collectedMinor;
}

class CategoryBreakdown {
  const CategoryBreakdown({
    required this.category,
    required this.totalMinor,
    required this.purchaseCount,
  });

  final PurchaseCategory category;
  final int totalMinor;
  final int purchaseCount;
}

class FriendPaybackStat {
  const FriendPaybackStat({
    required this.friend,
    required this.avgPaybackDays,
    required this.settledCount,
    required this.totalPaidMinor,
    required this.currentlyOwedMinor,
  });

  final Friend friend;
  final double? avgPaybackDays;
  final int settledCount;
  final int totalPaidMinor;
  final int currentlyOwedMinor;
}

/// Shared by the dashboard and Insights. Skip chart and ranking work on Home.
class PurchaseTotals {
  const PurchaseTotals({
    required this.fronted,
    required this.owed,
    required this.recovered,
    required this.active,
  });

  final int fronted;
  final int owed;
  final int recovered;
  final int active;

  double get recoveryRate {
    final expected = owed + recovered;
    return expected == 0 ? 1 : recovered / expected;
  }

  factory PurchaseTotals.fromPurchases(List<PurchaseDetail> purchases) {
    var fronted = 0, owed = 0, recovered = 0, active = 0;
    for (final p in purchases) {
      fronted += p.totalMinor;
      final remaining = p.remainingMinor;
      owed += remaining;
      recovered += p.totalCollectedMinor;
      if (remaining > 0) active++;
    }
    return PurchaseTotals(fronted: fronted, owed: owed, recovered: recovered, active: active);
  }
}

class InsightsData {
  const InsightsData({
    required this.totalFrontedLifetimeMinor,
    required this.totalOwedToMeMinor,
    required this.totalRecoveredMinor,
    required this.recoveryRate,
    required this.overallAvgPaybackDays,
    required this.monthlyCashflow,
    required this.categoryBreakdowns,
    required this.friendStats,
    required this.totalPurchasesCount,
    required this.activePurchasesCount,
  });

  final int totalFrontedLifetimeMinor;
  final int totalOwedToMeMinor;
  final int totalRecoveredMinor;
  final double recoveryRate;
  final double? overallAvgPaybackDays;
  final List<MonthlyCashflow> monthlyCashflow;
  final List<CategoryBreakdown> categoryBreakdowns;
  final List<FriendPaybackStat> friendStats;
  final int totalPurchasesCount;
  final int activePurchasesCount;
}

/// Input DTO when creating or updating a purchase.
class PurchaseSaveInput {
  const PurchaseSaveInput({
    this.id,
    required this.title,
    required this.totalMinor,
    required this.myShareMinor,
    this.myWeight,
    required this.includeSelf,
    required this.category,
    required this.splitMode,
    required this.purchaseDate,
    this.dueDate,
    this.location,
    this.notes,
    required this.friendSharesMinor,
    this.friendWeights = const {},
    this.items = const [],
  });

  final String? id;
  final String title;
  final int totalMinor;
  final int myShareMinor;
  final double? myWeight;
  final bool includeSelf;
  final PurchaseCategory category;
  final SplitMode splitMode;
  final DateTime purchaseDate;
  final DateTime? dueDate;
  final String? location;
  final String? notes;
  final Map<String, int> friendSharesMinor;
  final Map<String, double> friendWeights;
  final List<ItemizedLineInput> items;
}

class BulkPaymentResult {
  const BulkPaymentResult({
    required this.batchId,
    required this.appliedMinor,
    required this.unappliedMinor,
    required this.settledSharesCount,
    required this.createdPaymentIds,
  });

  final String batchId;
  final int appliedMinor;
  final int unappliedMinor;
  final int settledSharesCount;
  final List<String> createdPaymentIds;
}
