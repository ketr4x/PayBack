import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/theme.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/constants/currencies.dart';
import 'package:payback/core/constants/payment_methods.dart';
import 'package:payback/core/utils/money_formatter.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';
import 'package:payback/features/friends/friend_profile_screen.dart';
import 'package:payback/providers/app_providers.dart';
import 'package:payback/shared/widgets/payment_sheet.dart';

void main() {
  test(
    'money input accepts fractional amounts and validates digit grouping',
    () {
      for (final (raw, expected) in [
        ('.50', 50),
        (',5', 50),
        ('0001,', 100),
        ('1\u202f234\u202f567,89', 123456789),
        ('999 999 999.99', 99999999999),
      ]) {
        expect(MoneyFormatter.parseToMinorUnits(raw), expected, reason: raw);
      }
      for (final raw in [
        '',
        '.',
        ',',
        '1.2 3',
        '1 2',
        '1 234 56',
        '2.345',
        '1.2,3',
        '-.1',
        '1e100',
        '99999999999999999999999',
      ]) {
        expect(MoneyFormatter.parseToMinorUnits(raw), isNull, reason: raw);
      }
      // A friend's total can exceed the limit for an individual purchase.
      expect(
        MoneyFormatter.parseToMinorUnits(
          '1000000000',
          maxMinorUnits: 100000000000,
        ),
        100000000000,
      );
      expect(
        MoneyFormatter.parseToMinorUnits(
          '1000000000.01',
          maxMinorUnits: 100000000000,
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'custom payment validates before saving and previews remaining balance',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      PaymentSheetResult? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: PayBackTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showRecordPaymentSheet(
                    context,
                    title: 'Lunch',
                    subtitle: 'Payment from Jo',
                    remainingMinor: 101,
                    currency: CurrencyConfig.pln,
                    prefillFullAmount: false,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final amount = find.byType(TextField).first;
      final confirm = find.text('Record Payment');
      expect(tester.widget<TextField>(amount).controller!.text, isEmpty);
      tester.view.viewInsets = FakeViewPadding(
        bottom: 250 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(confirm).dy, lessThan(568 - 250));
      for (final invalid in ['0', '1 0', '1,02', ',123']) {
        await tester.enterText(amount, invalid);
        await tester.pumpAndSettle();
        expect(find.textContaining('Enter 0,01 zł to 1,01 zł'), findsOneWidget);
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(result, isNull);
      }
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(find.text('50%'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(amount).controller!.text, '0,51');
      expect(find.text('0,50 zł left after payment'), findsOneWidget);
      await tester.tap(find.text('Full · 1,01 zł'));
      await tester.pumpAndSettle();
      expect(find.text('This clears the balance.'), findsOneWidget);
      await tester.enterText(amount, ',70');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cash'));
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '  change  ');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('Received '));
      await tester.tap(find.textContaining('Received '));
      await tester.pumpAndSettle();
      final calendar = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(DateUtils.isSameDay(calendar.lastDate, DateTime.now()), isTrue);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result!.amountMinor, 70);
      expect(result!.method, PaymentMethod.cash);
      expect(result!.note, 'change');
    },
  );

  testWidgets(
    'profile applies one payment oldest first and undoes the entire transfer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = PaybackRepository(db);
      final id = await repo.createFriend(name: 'Sam');
      for (final day in [1, 2]) {
        await repo.savePurchase(
          PurchaseSaveInput(
            title: 'Ride $day',
            totalMinor: 300,
            myShareMinor: 0,
            includeSelf: false,
            category: PurchaseCategory.other,
            splitMode: SplitMode.equal,
            purchaseDate: DateTime(2024, 1, day),
            friendSharesMinor: {id: 300},
          ),
        );
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: PayBackTheme.light(),
            home: FriendProfileScreen(friendId: id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record Payment'));
      await tester.pumpAndSettle();
      expect(
        find.text('2 open purchases. The oldest is paid first.'),
        findsOneWidget,
      );
      final amount = find.byType(TextField).first;
      expect(tester.widget<TextField>(amount).controller!.text, '6,00');
      await tester.enterText(amount, '4,50');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record Payment').last);
      await tester.pumpAndSettle();
      expect(find.text('Recorded 4,50 zł from Sam.'), findsOneWidget);
      final purchases = await repo.watchPurchases().first;
      expect(
        purchases
            .singleWhere((p) => p.title == 'Ride 1')
            .shares
            .single
            .paidMinor,
        300,
      );
      expect(
        purchases
            .singleWhere((p) => p.title == 'Ride 2')
            .shares
            .single
            .paidMinor,
        150,
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final reset = await repo.watchPurchases().first;
      expect(reset.every((p) => p.shares.single.paidMinor == 0), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
