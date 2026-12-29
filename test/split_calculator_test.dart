import 'package:flutter_test/flutter_test.dart';
import 'package:payback/core/constants/currencies.dart';
import 'package:payback/core/utils/money_formatter.dart';
import 'package:payback/core/utils/split_calculator.dart';

void main() {
  group('MoneyFormatter', () {
    test('formats PLN with comma decimal and trailing symbol', () {
      expect(MoneyFormatter.format(4250, CurrencyConfig.pln), '42,50 zł');
      expect(MoneyFormatter.format(123456, CurrencyConfig.pln), '1 234,56 zł');
      expect(
        MoneyFormatter.format(5000, CurrencyConfig.pln, compactZeroDecimals: true),
        '50 zł',
      );
    });

    test('formats USD with leading dollar symbol', () {
      expect(MoneyFormatter.format(1999, CurrencyConfig.usd), '\$19.99');
      expect(MoneyFormatter.format(-500, CurrencyConfig.usd), '-\$5.00');
    });

    test('parses comma, dot, and space formatted inputs cleanly', () {
      expect(MoneyFormatter.parseToMinorUnits('42,50'), 4250);
      expect(MoneyFormatter.parseToMinorUnits('42.5'), 4250);
      expect(MoneyFormatter.parseToMinorUnits('1 200,99'), 120099);
      expect(MoneyFormatter.parseToMinorUnits('100'), 10000);
      expect(MoneyFormatter.parseToMinorUnits('-5'), isNull);
      expect(MoneyFormatter.parseToMinorUnits('abc'), isNull);
      // Overflow guard: huge values must be rejected instead of wrapping 64-bit int
      expect(MoneyFormatter.parseToMinorUnits('184467440737095517'), isNull);
      expect(MoneyFormatter.parseToMinorUnits('1000000000'), isNull);
    });
  });

  group('SplitCalculator', () {
    test('equal split handles remainder cents deterministically even with 35 participants', () {
      final friends = List.generate(34, (i) => 'f$i');
      final res = SplitCalculator.calculateEqual(
        totalMinor: 36,
        friendIds: friends,
        includeSelf: true,
      );
      expect(res.isValid, isTrue);
      expect(res.myShareMinor, 2);
      expect(res.friendSharesMinor.values.every((v) => v == 1), isTrue);
      expect(res.myShareMinor + res.totalFriendsOwedMinor, 36);
    });

    test('shares split rejects NaN, Infinity, and negative weights', () {
      expect(
        SplitCalculator.calculateShares(
          totalMinor: 1000,
          friendWeights: {'f1': double.nan},
          myWeight: 1,
          includeSelf: true,
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculateShares(
          totalMinor: 1000,
          friendWeights: {'f1': double.infinity},
          myWeight: 1,
          includeSelf: true,
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculateShares(
          totalMinor: 1000,
          friendWeights: {'f1': -1},
          myWeight: 1,
          includeSelf: true,
        ).isValid,
        isFalse,
      );
    });

    test('equal split handles remainder cents with zero drift', () {
      // 100.00 zł split among Me + 2 friends = 33.34 (Me), 33.33, 33.33
      final res = SplitCalculator.calculateEqual(
        totalMinor: 10000,
        friendIds: ['f1', 'f2'],
        includeSelf: true,
      );
      expect(res.isValid, isTrue);
      expect(res.myShareMinor, 3334);
      expect(res.friendSharesMinor['f1'], 3333);
      expect(res.friendSharesMinor['f2'], 3333);
      expect(res.myShareMinor + res.totalFriendsOwedMinor, 10000);
    });

    test('equal split excluding self assigns entire amount to friends', () {
      final res = SplitCalculator.calculateEqual(
        totalMinor: 1000,
        friendIds: ['f1', 'f2', 'f3'],
        includeSelf: false,
      );
      expect(res.isValid, isTrue);
      expect(res.myShareMinor, 0);
      expect(res.totalFriendsOwedMinor, 1000);
      expect(res.friendSharesMinor.values.toList(), [334, 333, 333]);
    });

    test('exact split validates exact total match', () {
      final bad = SplitCalculator.calculateExact(
        totalMinor: 5000,
        friendAmountsMinor: {'f1': 2000, 'f2': 2000},
        myAmountMinor: 500,
        includeSelf: true,
      );
      expect(bad.isValid, isFalse);

      final good = SplitCalculator.calculateExact(
        totalMinor: 5000,
        friendAmountsMinor: {'f1': 2000, 'f2': 2000},
        myAmountMinor: 1000,
        includeSelf: true,
      );
      expect(good.isValid, isTrue);
      expect(good.myShareMinor, 1000);
      expect(good.totalFriendsOwedMinor, 4000);
    });

    test('shares split distributes proportionally (e.g. 2 tickets vs 1 ticket)', () {
      final res = SplitCalculator.calculateShares(
        totalMinor: 60000, // 4 tickets x 150 zl
        friendWeights: {'maja': 1, 'tomek': 2},
        myWeight: 1,
        includeSelf: true,
      );
      expect(res.isValid, isTrue);
      expect(res.myShareMinor, 15000);
      expect(res.friendSharesMinor['maja'], 15000);
      expect(res.friendSharesMinor['tomek'], 30000);
    });

    test('itemized split sums per-item assignments accurately', () {
      final res = SplitCalculator.calculateItemized(
        items: const [
          ItemizedLineInput(
            name: 'Pizzas',
            amountMinor: 13500,
            assigneeIds: [kSelfParticipantId, 'kuba', 'tomek'],
          ),
          ItemizedLineInput(
            name: 'Fries',
            amountMinor: 4000,
            assigneeIds: [kSelfParticipantId, 'kuba', 'tomek', 'zosia'],
          ),
          ItemizedLineInput(
            name: 'Spritz',
            amountMinor: 4000,
            assigneeIds: ['tomek', 'zosia'],
          ),
        ],
      );
      expect(res.isValid, isTrue);
      expect(res.totalMinor, 21500);
      expect(res.myShareMinor, 5500);
      expect(res.friendSharesMinor['kuba'], 5500);
      expect(res.friendSharesMinor['tomek'], 7500);
      expect(res.friendSharesMinor['zosia'], 3000);
    });
  });
}
