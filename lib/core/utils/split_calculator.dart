/// Split modes supported when creating or editing a group purchase.
enum SplitMode {
  equal('equal', 'Equal'),
  exact('exact', 'Exact'),
  shares('shares', 'Shares'),
  itemized('itemized', 'Itemized');

  const SplitMode(this.id, this.label);

  final String id;
  final String label;

  static SplitMode fromId(String id) {
    return SplitMode.values.firstWhere(
      (m) => m.id == id,
      orElse: () => SplitMode.equal,
    );
  }
}

/// Sentinel participant ID representing the user ("Me") when calculating splits.
const String kSelfParticipantId = '__SELF__';

class ItemizedLineInput {
  const ItemizedLineInput({
    required this.name,
    required this.amountMinor,
    required this.assigneeIds,
  });

  final String name;
  final int amountMinor;
  /// Participant IDs (friend IDs and/or [kSelfParticipantId]).
  final List<String> assigneeIds;
}

class SplitCalculationResult {
  const SplitCalculationResult({
    required this.totalMinor,
    required this.myShareMinor,
    required this.friendSharesMinor,
    required this.isValid,
    this.errorMessage,
  });

  final int totalMinor;
  final int myShareMinor;
  /// Ordered map of friendId -> owed amount in minor units.
  final Map<String, int> friendSharesMinor;
  final bool isValid;
  final String? errorMessage;

  int get totalFriendsOwedMinor =>
      friendSharesMinor.values.fold<int>(0, (sum, v) => sum + v);
}

/// Cent-accurate integer split calculator. Guarantees that the sum of
/// `myShareMinor + sum(friendSharesMinor)` ALWAYS equals `totalMinor` when valid.
class SplitCalculator {
  const SplitCalculator._();

  /// Equal split across [friendIds] (and optionally the payer if [includeSelf]).
  /// Uses exact integer division + remainder distributed in participant order
  /// (starting with self when included) with zero floating-point precision loss.
  static SplitCalculationResult calculateEqual({
    required int totalMinor,
    required List<String> friendIds,
    required bool includeSelf,
  }) {
    if (totalMinor <= 0) {
      return const SplitCalculationResult(
        totalMinor: 0,
        myShareMinor: 0,
        friendSharesMinor: {},
        isValid: false,
        errorMessage: 'Enter an amount greater than zero.',
      );
    }
    final uniqueFriends = friendIds.toSet().toList();
    if (uniqueFriends.isEmpty) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: includeSelf ? totalMinor : 0,
        friendSharesMinor: const {},
        isValid: false,
        errorMessage: 'Select at least one friend to split with.',
      );
    }

    final participantIds = [
      if (includeSelf) kSelfParticipantId,
      ...uniqueFriends,
    ];
    final distributed = _distributeEqual(
      totalMinor: totalMinor,
      participantIds: participantIds,
    );

    final myShare = includeSelf ? (distributed[kSelfParticipantId] ?? 0) : 0;
    final friendMap = <String, int>{
      for (final id in uniqueFriends) id: distributed[id] ?? 0,
    };

    return SplitCalculationResult(
      totalMinor: totalMinor,
      myShareMinor: myShare,
      friendSharesMinor: friendMap,
      isValid: true,
    );
  }

  /// Exact amount split where each friend (and optionally self) has an explicit
  /// minor-unit amount. Must sum exactly to [totalMinor].
  static SplitCalculationResult calculateExact({
    required int totalMinor,
    required Map<String, int> friendAmountsMinor,
    required int myAmountMinor,
    required bool includeSelf,
  }) {
    if (totalMinor <= 0) {
      return const SplitCalculationResult(
        totalMinor: 0,
        myShareMinor: 0,
        friendSharesMinor: {},
        isValid: false,
        errorMessage: 'Enter an amount greater than zero.',
      );
    }
    if (friendAmountsMinor.isEmpty) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: includeSelf ? myAmountMinor : 0,
        friendSharesMinor: const {},
        isValid: false,
        errorMessage: 'Select at least one friend.',
      );
    }

    final myShare = includeSelf ? myAmountMinor : 0;
    if (myShare < 0 || friendAmountsMinor.values.any((v) => v < 0)) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: myShare,
        friendSharesMinor: Map.unmodifiable(friendAmountsMinor),
        isValid: false,
        errorMessage: 'Shares cannot be negative.',
      );
    }

    final sum = myShare + friendAmountsMinor.values.fold<int>(0, (a, b) => a + b);
    final diff = totalMinor - sum;
    if (diff != 0) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: myShare,
        friendSharesMinor: Map.unmodifiable(friendAmountsMinor),
        isValid: false,
        errorMessage: diff > 0
            ? 'Assigned shares are short by ${_minorToHint(diff)}.'
            : 'Assigned shares exceed total by ${_minorToHint(-diff)}.',
      );
    }

    return SplitCalculationResult(
      totalMinor: totalMinor,
      myShareMinor: myShare,
      friendSharesMinor: Map.unmodifiable(friendAmountsMinor),
      isValid: true,
    );
  }

  /// Proportional split by integer/decimal shares (e.g., Sam got 2 tickets,
  /// Alex got 1 ticket, Me got 1 ticket).
  static SplitCalculationResult calculateShares({
    required int totalMinor,
    required Map<String, double> friendWeights,
    required double myWeight,
    required bool includeSelf,
  }) {
    if (totalMinor <= 0) {
      return const SplitCalculationResult(
        totalMinor: 0,
        myShareMinor: 0,
        friendSharesMinor: {},
        isValid: false,
        errorMessage: 'Enter an amount greater than zero.',
      );
    }
    if (friendWeights.isEmpty) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: 0,
        friendSharesMinor: const {},
        isValid: false,
        errorMessage: 'Select at least one friend.',
      );
    }

    // Validate all weights are finite and non-negative.
    if (includeSelf && (!myWeight.isFinite || myWeight < 0)) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: 0,
        friendSharesMinor: {for (final id in friendWeights.keys) id: 0},
        isValid: false,
        errorMessage: 'Shares must be valid non-negative numbers.',
      );
    }
    for (final w in friendWeights.values) {
      if (!w.isFinite || w < 0) {
        return SplitCalculationResult(
          totalMinor: totalMinor,
          myShareMinor: 0,
          friendSharesMinor: {for (final id in friendWeights.keys) id: 0},
          isValid: false,
          errorMessage: 'Shares must be valid non-negative numbers.',
        );
      }
    }

    final weights = <String, double>{
      if (includeSelf && myWeight > 0) kSelfParticipantId: myWeight,
      ...friendWeights,
    };

    final totalWeight = weights.values.fold<double>(0.0, (a, b) => a + b);
    if (!totalWeight.isFinite || totalWeight <= 0) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: 0,
        friendSharesMinor: {for (final id in friendWeights.keys) id: 0},
        isValid: false,
        errorMessage: 'Total shares must be greater than zero.',
      );
    }

    final distributed = _distributeByWeights(
      totalMinor: totalMinor,
      weights: weights,
    );
    final myShare = includeSelf ? (distributed[kSelfParticipantId] ?? 0) : 0;
    final friendMap = <String, int>{
      for (final id in friendWeights.keys) id: distributed[id] ?? 0,
    };

    return SplitCalculationResult(
      totalMinor: totalMinor,
      myShareMinor: myShare,
      friendSharesMinor: friendMap,
      isValid: true,
    );
  }

  /// Itemized receipt split: each line item is divided equally among its
  /// assigned participants (which can include [kSelfParticipantId]).
  /// Total purchase amount is the sum of all line items.
  static SplitCalculationResult calculateItemized({
    required List<ItemizedLineInput> items,
  }) {
    if (items.isEmpty) {
      return const SplitCalculationResult(
        totalMinor: 0,
        myShareMinor: 0,
        friendSharesMinor: {},
        isValid: false,
        errorMessage: 'Add at least one receipt item.',
      );
    }

    var totalMinor = 0;
    var myShareMinor = 0;
    final friendTotals = <String, int>{};

    for (final item in items) {
      if (item.amountMinor <= 0) {
        return const SplitCalculationResult(
          totalMinor: 0,
          myShareMinor: 0,
          friendSharesMinor: {},
          isValid: false,
          errorMessage: 'Every item must have an amount greater than zero.',
        );
      }
      if (item.assigneeIds.isEmpty) {
        return SplitCalculationResult(
          totalMinor: totalMinor,
          myShareMinor: myShareMinor,
          friendSharesMinor: friendTotals,
          isValid: false,
          errorMessage:
              'Assign "${item.name.isEmpty ? 'Item' : item.name}" to at least one person.',
        );
      }
      totalMinor += item.amountMinor;
      final uniqueAssignees = item.assigneeIds.toSet().toList();
      final split = _distributeEqual(
        totalMinor: item.amountMinor,
        participantIds: uniqueAssignees,
      );
      for (final entry in split.entries) {
        if (entry.key == kSelfParticipantId) {
          myShareMinor += entry.value;
        } else {
          friendTotals[entry.key] = (friendTotals[entry.key] ?? 0) + entry.value;
        }
      }
    }

    if (friendTotals.isEmpty) {
      return SplitCalculationResult(
        totalMinor: totalMinor,
        myShareMinor: myShareMinor,
        friendSharesMinor: const {},
        isValid: false,
        errorMessage: 'Assign at least one item to a friend.',
      );
    }

    return SplitCalculationResult(
      totalMinor: totalMinor,
      myShareMinor: myShareMinor,
      friendSharesMinor: friendTotals,
      isValid: true,
    );
  }

  /// Exact integer division + deterministic remainder distribution.
  static Map<String, int> _distributeEqual({
    required int totalMinor,
    required List<String> participantIds,
  }) {
    if (participantIds.isEmpty) return {};
    final count = participantIds.length;
    final base = totalMinor ~/ count;
    final remainder = totalMinor % count;
    return {
      for (var i = 0; i < count; i++)
        participantIds[i]: base + (i < remainder ? 1 : 0),
    };
  }

  /// Largest Remainder Method using exact scaled BigInt arithmetic and
  /// deterministic index tie-breaking (so equal remainders always preserve
  /// participant order, placing self first when included).
  static Map<String, int> _distributeByWeights({
    required int totalMinor,
    required Map<String, double> weights,
  }) {
    const scale = 10000;
    final scaled = <({String key, int index, BigInt weight})>[];
    var idx = 0;
    for (final entry in weights.entries) {
      final w = BigInt.from((entry.value * scale).round());
      if (w > BigInt.zero) {
        scaled.add((key: entry.key, index: idx, weight: w));
      }
      idx++;
    }
    if (scaled.isEmpty) return {for (final id in weights.keys) id: 0};

    final totalWeight = scaled.fold<BigInt>(BigInt.zero, (s, e) => s + e.weight);
    final totalBig = BigInt.from(totalMinor);
    final floors = <String, int>{};
    final remainders = <({String key, int index, BigInt rem})>[];

    var assigned = 0;
    for (final item in scaled) {
      final numerator = totalBig * item.weight;
      final floored = (numerator ~/ totalWeight).toInt();
      final rem = numerator % totalWeight;
      floors[item.key] = floored;
      assigned += floored;
      remainders.add((key: item.key, index: item.index, rem: rem));
    }

    var leftover = totalMinor - assigned;
    remainders.sort((a, b) {
      final cmp = b.rem.compareTo(a.rem);
      if (cmp != 0) return cmp;
      return a.index.compareTo(b.index);
    });

    var rIdx = 0;
    while (leftover > 0 && remainders.isNotEmpty) {
      final key = remainders[rIdx % remainders.length].key;
      floors[key] = (floors[key] ?? 0) + 1;
      leftover--;
      rIdx++;
    }

    return {
      for (final id in weights.keys) id: floors[id] ?? 0,
    };
  }

  static String _minorToHint(int minor) {
    final major = minor ~/ 100;
    final rem = minor % 100;
    return '$major.${rem.toString().padLeft(2, '0')}';
  }
}
