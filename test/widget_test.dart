import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/app.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/providers/app_providers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PayBackApp(),
    );
  }

  Future<void> createPurchase() async {
    final repo = PaybackRepository(db);
    final a = await repo.createFriend(name: 'Alex');
    final b = await repo.createFriend(name: 'Jo');
    await repo.saveSquad(
      name: 'Lunch group',
      emoji: '🌮',
      color: 0xff059669,
      memberFriendIds: [a, b],
    );
    await repo.savePurchase(
      PurchaseSaveInput(
        title: 'Lunch',
        totalMinor: 12000,
        myShareMinor: 4000,
        includeSelf: true,
        category: PurchaseCategory.food,
        splitMode: SplitMode.equal,
        purchaseDate: DateTime.now().subtract(const Duration(days: 3)),
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
        friendSharesMinor: {a: 4000, b: 4000},
      ),
    );
  }

  testWidgets('fresh install starts empty with one purchase action', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('New Purchase'), findsOneWidget);
    expect(find.text('All Settled'), findsNothing);
    expect(find.text('Owed to You'), findsNothing);
    await tester.tap(find.text('New Purchase'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('purchaseTitle')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('New Purchase'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Squads'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Squads'));
    await tester.pumpAndSettle();
    expect(find.text('New Squad'), findsOneWidget);
    expect(await db.select(db.friends).get(), isEmpty);
    expect(await db.select(db.purchases).get(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('Home updates balances without loading the Insights report', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await createPurchase();
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final container = tester.container();
    expect(container.read(insightsProvider.exists), isFalse);
    final purchase = container.read(purchasesProvider).requireValue.single;
    await container
        .read(repositoryProvider)
        .recordPayment(shareId: purchase.shares.first.id, amountMinor: 2000);
    await tester.pumpAndSettle();
    final totals = container.read(purchaseTotalsProvider);
    expect(totals.fronted, 12000);
    expect(totals.recovered, 2000);
    expect(totals.owed, 6000);
    expect(totals.active, 1);
    expect(totals.recoveryRate, .25);
    expect(container.read(insightsProvider.exists), isFalse);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(container.read(insightsProvider.exists), isTrue);
    final report = container.read(insightsProvider).requireValue;
    expect(report.totalOwedToMeMinor, totals.owed);
    expect(report.totalRecoveredMinor, totals.recovered);
    expect(report.recoveryRate, totals.recoveryRate);
    expect(report.friendStats.first.totalPaidMinor, totals.recovered);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('full tab navigation and purchase payment with undo', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await createPurchase();
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('PayBack'), findsWidgets);
    expect(find.text('1 overdue purchase'), findsOneWidget);

    // Switch to Purchases tab
    await tester.tap(find.text('Purchases'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);

    // Open Purchase Detail screen
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('Mark Paid'), findsWidgets);
    await tester.ensureVisible(find.text('Mark Paid').first);
    await tester.tap(find.text('Mark Paid').first);
    await tester.pumpAndSettle();
    final repo = PaybackRepository(db);
    expect((await repo.watchPurchases().first).single.remainingMinor, 4000);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await repo.watchPurchases().first).single.remainingMinor, 8000);

    // Navigate back to Purchases tab
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Switch to Friends tab
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('Jo'), findsOneWidget);

    // Open Friend Profile screen
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(find.text('Copy Reminder'), findsOneWidget);

    // Navigate back
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Switch to Insights tab
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('Insights & Stats'), findsOneWidget);
    expect(find.text('Monthly Cashflow'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Payback Speed Leaderboard'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Payback Speed Leaderboard'), findsOneWidget);

    // Open Settings screen
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Export backup'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Export backup'), findsOneWidget);

    // Clean unmount to flush Drift stream cleanup timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'compact 360x640 viewport renders Home and Friend Profile without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await createPurchase();
      await tester.pumpAndSettle();

      expect(find.text('PayBack'), findsWidgets);

      // Open Friends -> Alex
      await tester.tap(find.text('Friends'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex'));
      await tester.pumpAndSettle();
      expect(find.text('Copy Reminder'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('Squads screen and Add Purchase screen render cleanly', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await createPurchase();
    await tester.pumpAndSettle();

    // Open Squads screen from Home quick action
    await tester.ensureVisible(find.text('Squads'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Squads'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch group'), findsOneWidget);

    // Tap New Purchase from Lunch group squad
    await tester.tap(find.text('New Purchase').first);
    await tester.pumpAndSettle();

    // AddPurchaseScreen opens with all 4 split modes visible
    expect(find.text('Equal'), findsOneWidget);
    expect(find.text('Exact'), findsOneWidget);
    expect(find.text('Shares'), findsOneWidget);
    expect(find.text('Itemized'), findsOneWidget);

    // Clean unmount to flush Drift stream cleanup timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'unfolded Fold7 840x960 viewport switches to NavigationRail cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(840, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await createPurchase();
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();
      expect(find.text('Overall Recovery'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('large text and balances on a compact dashboard and Insights', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = PaybackRepository(db);
    final id = await repo.createFriend(name: 'A very long contact name');
    await repo.savePurchase(
      PurchaseSaveInput(
        title: 'Tickets',
        totalMinor: 99999999999,
        myShareMinor: 0,
        includeSelf: false,
        category: PurchaseCategory.trips,
        splitMode: SplitMode.equal,
        purchaseDate: DateTime.now().subtract(const Duration(days: 3)),
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
        friendSharesMinor: {id: 99999999999},
      ),
    );
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -510));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
