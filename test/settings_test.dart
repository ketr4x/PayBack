import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/app.dart';
import 'package:payback/data/database/app_database.dart';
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

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PayBackApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('cover screen can change theme, currency and split defaults', (
    tester,
  ) async {
    await open(tester, const Size(344, 780));
    await tap(tester, 'Dark');
    expect((await repo.getSettings()).themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Settings'))).brightness,
      Brightness.dark,
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    await tap(tester, 'Currency');
    await tap(tester, 'Euro');
    expect((await repo.getSettings()).currencyCode, 'EUR');
    await tap(tester, 'Include me in splits');
    expect((await repo.getSettings()).defaultIncludeSelf, isFalse);
    expect(
      identical(tester.widget<MaterialApp>(find.byType(MaterialApp)), app),
      isTrue,
    );
    await close(tester);
  });

  testWidgets(
    'payment details stay private outside the editor and can be removed',
    (tester) async {
      await open(tester, const Size(360, 640));
      await tap(tester, 'Payment details');
      await tester.enterText(find.byType(TextField), ' @payme ');
      await tester.pumpAndSettle();
      await tap(tester, 'Save');
      expect((await repo.getSettings()).paymentDetails, '@payme');
      expect(find.text('Included in reminders'), findsOneWidget);
      expect(find.textContaining('@payme'), findsNothing);
      await tap(tester, 'Payment details');
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tap(tester, 'Cancel');
      expect((await repo.getSettings()).paymentDetails, '@payme');
      await tap(tester, 'Payment details');
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tap(tester, 'Save');
      expect((await repo.getSettings()).paymentDetails, isEmpty);
      await close(tester);
    },
  );

  testWidgets(
    'unfolded screen separates backups from preferences and confirms removal',
    (tester) async {
      await repo.createFriend(name: 'Pat');
      await open(tester, const Size(840, 850));
      expect(
        tester.getTopLeft(find.text('Backup & data')).dx,
        greaterThan(tester.getTopLeft(find.text('Appearance')).dx),
      );
      await tap(tester, 'Export backup');
      expect(find.text('Copy JSON to clipboard'), findsOneWidget);
      expect(find.text('Share JSON file'), findsOneWidget);
      await tester.tapAt(const Offset(20, 50));
      await tester.pumpAndSettle();
      await tap(tester, 'Clear local data');
      await tap(tester, 'Cancel');
      expect((await db.select(db.friends).get()).single.name, 'Pat');
      await close(tester);
    },
  );

  testWidgets('settings work with large text on a compact screen', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, const Size(320, 640));
    await tap(tester, 'Currency');
    await tap(tester, 'Euro');
    await tap(tester, 'Payment details');
    tester.view.viewInsets = FakeViewPadding(
      bottom: 280 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tap(tester, 'Cancel');
    await close(tester);
  });
}
