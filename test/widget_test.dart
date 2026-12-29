import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:payback/app/app.dart';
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
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: const PayBackApp(),
    );
  }

  testWidgets('onboarding demo data load and full tab navigation flow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Home renders branded title and empty onboarding CTA
    expect(find.text('PayBack'), findsWidgets);
    expect(find.text('Load Demo Data'), findsWidgets);

    // Tap Load Demo Data to populate realistic cinema/pizza/concert data
    await tester.tap(find.text('Load Demo Data').first);
    await tester.pumpAndSettle();

    // Demo purchases should appear on Home
    expect(find.text('Dune: Messiah IMAX Tickets'), findsOneWidget);

    // Switch to Purchases tab
    await tester.tap(find.text('Purchases'));
    await tester.pumpAndSettle();
    expect(find.text('Dune: Messiah IMAX Tickets'), findsOneWidget);
    expect(find.text('Neapolitan Pizza & Drinks'), findsOneWidget);

    // Open Purchase Detail screen
    await tester.tap(find.text('Dune: Messiah IMAX Tickets'));
    await tester.pumpAndSettle();
    expect(find.text('Kuba Nowak'), findsOneWidget);
    expect(find.text('Mark Paid'), findsWidgets);

    // Navigate back to Purchases tab
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Switch to Friends tab
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.text('Kuba Nowak'), findsOneWidget);
    expect(find.text('Tomek Zieliński'), findsOneWidget);

    // Open Friend Profile screen
    await tester.tap(find.text('Kuba Nowak'));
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
      find.text('Export & Share JSON Backup'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Export & Share JSON Backup'), findsOneWidget);

    // Clean unmount to flush Drift stream cleanup timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('compact 360x640 viewport renders Home and Friend Profile without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PayBackApp)),
    );
    await container.read(repositoryProvider).seedDemoData();
    await tester.pumpAndSettle();

    expect(find.text('PayBack'), findsWidgets);

    // Open Friends -> Kuba Nowak (has overdue Neapolitan Pizza share)
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kuba Nowak'));
    await tester.pumpAndSettle();
    expect(find.text('Copy Reminder'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('Squads screen and Add Purchase screen render cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Load demo data via repository directly
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PayBackApp)),
    );
    await container.read(repositoryProvider).seedDemoData();
    await tester.pumpAndSettle();

    // Open Squads screen from Home quick action
    await tester.tap(find.text('Squads'));
    await tester.pumpAndSettle();
    expect(find.text('Cinema Crew'), findsOneWidget);
    expect(find.text('Weekend Squad'), findsOneWidget);

    // Tap New Purchase from Cinema Crew squad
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

  testWidgets('unfolded Fold7 840x960 viewport switches to NavigationRail cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(840, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PayBackApp)),
    );
    await container.read(repositoryProvider).seedDemoData();
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('Overall Recovery'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
