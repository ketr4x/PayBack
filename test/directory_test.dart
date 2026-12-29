import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/theme.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';
import 'package:payback/features/friends/friends_screen.dart';
import 'package:payback/features/purchases/purchases_screen.dart';
import 'package:payback/providers/app_providers.dart';
import 'package:payback/shared/widgets/animated_money_text.dart';

void main() {
  late AppDatabase db;
  late PaybackRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PaybackRepository(db);
  });

  tearDown(() => db.close());

  Future<void> showScreen(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: PayBackTheme.light(), home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  Future<void> addPurchases() async {
    final first = await repo.createFriend(name: 'Sam', handle: '@sammy');
    final second = await repo.createFriend(name: 'Lee');
    for (final (friend, title, amount, category) in [
      (first, 'Lunch', 1250, PurchaseCategory.food),
      (second, 'Travel', 99999999999, PurchaseCategory.trips),
    ]) {
      await repo.savePurchase(
        PurchaseSaveInput(
          title: title,
          totalMinor: amount,
          myShareMinor: 0,
          includeSelf: false,
          category: category,
          splitMode: SplitMode.equal,
          purchaseDate: DateTime(2020),
          dueDate: friend == first ? DateTime(2020, 1, 2) : null,
          friendSharesMinor: {friend: amount},
        ),
      );
    }
  }

  testWidgets('empty directories present one primary action without filters', (
    tester,
  ) async {
    await showScreen(tester, const PurchasesScreen());
    expect(find.text('New Purchase'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await showScreen(tester, const FriendsScreen());
    expect(find.text('Add Friend'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Add Friend'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Add Friend').last;
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Please enter a name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '  Robin  ');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Robin'), findsOneWidget);
    expect(find.text('No splits yet'), findsOneWidget);
    expect(find.text('Settled'), findsOneWidget); // Only the filter, no badge.
    await unmount(tester);
  });

  testWidgets(
    'friend filters recompute balances and stay usable with little height',
    (tester) async {
      await addPurchases();
      await showScreen(tester, const FriendsScreen());
      expect(find.text('2 friends'), findsOneWidget);
      await tester.ensureVisible(find.text('Overdue').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overdue').first);
      await tester.pumpAndSettle();
      expect(find.text('Lee'), findsNothing);
      expect(
        tester
            .widget<AnimatedMoneyText>(find.byType(AnimatedMoneyText))
            .minorUnits,
        1250,
      );
      await tester.binding.setSurfaceSize(const Size(320, 220));
      await tester.enterText(find.byType(TextField), 'Lee');
      await tester.pumpAndSettle();
      final clear = find.text('Clear filters');
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.binding.setSurfaceSize(const Size(320, 640));
      await tester.pumpAndSettle();
      expect(find.text('2 friends'), findsOneWidget);
      await unmount(tester);
    },
  );

  testWidgets('large text and balances fit narrow lists and the friend form', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await addPurchases();
    await showScreen(tester, const PurchasesScreen());
    await tester.scrollUntilVisible(
      find.text('Travel'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await showScreen(tester, const FriendsScreen());
    await tester.tap(find.text('Add Friend'));
    await tester.pumpAndSettle();
    expect(find.text('Name *'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('purchases support handle search, category filtering and reset', (
    tester,
  ) async {
    await addPurchases();
    await showScreen(tester, const PurchasesScreen());
    expect(find.text('2 purchases'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' @SAMMY ');
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Travel'), findsNothing);
    await tester.ensureVisible(find.text('Trips & Rides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trips & Rides'));
    await tester.pumpAndSettle();
    expect(find.text('No matching purchases'), findsOneWidget);
    await tester.ensureVisible(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('2 purchases'), findsOneWidget);
    await unmount(tester);
  });
}
