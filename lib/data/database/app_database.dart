import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';
part 'legacy_cleanup.dart';

@DriftDatabase(
  tables: [
    Friends,
    Squads,
    SquadMembers,
    Purchases,
    PurchaseItems,
    PurchaseShares,
    Payments,
    AppSettingsTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'payback_db'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await into(appSettingsTable).insertOnConflictUpdate(
        AppSettingsTableCompanion.insert(id: const Value(1)),
      );
    },
    onUpgrade: (m, from, to) async {
      if (from == 1) {
        await customStatement('PRAGMA foreign_keys = ON');
        await transaction(() => _removeLegacyExamples(this));
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
