import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/app.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';
import 'package:payback/providers/app_providers.dart';

void main() {
  late AppDatabase db;
  late PaybackRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PaybackRepository(db);
  });
  tearDown(() => db.close());

  Future<void> openEditor(WidgetTester tester, String path) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PayBackApp(),
      ),
    );
    await tester.pumpAndSettle();
    tester.element(find.byType(Scaffold).first).push(path);
    await tester.pumpAndSettle();
  }

  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  final title = find.byKey(const ValueKey('purchaseTitle'));
  final amount = find.byKey(const ValueKey('purchaseAmount'));
  final save = find.widgetWithText(FilledButton, 'Save');

  testWidgets('first purchase adds a friend inline and saves an equal split', (
    tester,
  ) async {
    await openEditor(tester, '/purchases/new');
    await tester.enterText(amount, '23,51');
    await tester.enterText(title, 'Lunch');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final add = find.text('Add Friend');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name *'), 'Lee');
    final create = find.widgetWithText(FilledButton, 'Add Friend');
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('Friends · 1 selected'), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(title, findsNothing);
    final result = (await repo.watchPurchases().first).single;
    expect(result.title, 'Lunch');
    expect(result.myShareMinor, 1176);
    expect(result.shares.single.friend.name, 'Lee');
    expect(result.shares.single.shareMinor, 1175);
    await closeApp(tester);
  });

  testWidgets('back lets the user keep or discard a draft', (tester) async {
    await openEditor(tester, '/purchases/new');
    await tester.enterText(title, 'Draft');
    tester.view.viewInsets = FakeViewPadding(
      bottom: 500 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Draft'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    expect(await repo.watchPurchases().first, isEmpty);
    await closeApp(tester);
  });

  testWidgets('exact split distinguishes an empty amount from zero', (
    tester,
  ) async {
    final id = await repo.createFriend(name: 'Sam');
    await openEditor(tester, '/purchases/new?friendId=$id');
    await tester.enterText(amount, '40');
    await tester.enterText(title, 'Lunch');
    await tester.pumpAndSettle();
    final exact = find.text('Exact');
    await tester.ensureVisible(exact);
    await tester.tap(exact);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ValueKey((id, 0))), '40');
    await tester.pumpAndSettle();
    expect(find.text('Incomplete'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey((kSelfParticipantId, 0))),
      '0',
    );
    await tester.pumpAndSettle();
    expect(find.text('Balanced'), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final saved = (await repo.watchPurchases().first).single;
    expect(saved.splitMode, SplitMode.exact);
    expect(saved.myShareMinor, 0);
    expect(saved.remainingMinor, 4000);
    await closeApp(tester);
  });

  testWidgets(
    'editing keeps the original remainder cent and protects payments',
    (tester) async {
      final zoe = await repo.createFriend(name: 'Zoe');
      final ann = await repo.createFriend(name: 'Ann');
      final id = await repo.savePurchase(
        PurchaseSaveInput(
          title: 'Taxi',
          totalMinor: 501,
          myShareMinor: 0,
          includeSelf: false,
          category: PurchaseCategory.other,
          splitMode: SplitMode.equal,
          purchaseDate: DateTime(2026, 1, 1),
          friendSharesMinor: {zoe: 251, ann: 250},
        ),
      );
      final shares = (await repo.watchPurchases().first).single.shares;
      final paid = shares.firstWhere((s) => s.friend.id == zoe);
      await repo.recordPayment(shareId: paid.id, amountMinor: 251);
      await openEditor(tester, '/purchases/$id/edit');
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Zoe'))
            .onSelected,
        isNull,
      );
      expect(find.text('Still owed'), findsOneWidget);
      await tester.enterText(amount, '4');
      await tester.pumpAndSettle();
      expect(find.textContaining('Zoe already paid'), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(amount, '5.01');
      await tester.enterText(title, 'Cab');
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final saved = (await repo.watchPurchases().first).single;
      expect(saved.title, 'Cab');
      expect(saved.remainingMinor, 250);
      expect(saved.shares.firstWhere((s) => s.id == paid.id).shareMinor, 251);
      await closeApp(tester);
    },
  );
}
