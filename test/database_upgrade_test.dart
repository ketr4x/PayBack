import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';

// The version 2 migration is data-only. Version 1 used the same tables.
class _VersionOneDatabase extends AppDatabase {
  _VersionOneDatabase(File file) : super(NativeDatabase(file));

  @override
  int get schemaVersion => 1;
}

void main() {
  test(
    'upgrade preserves personal records, including groups and payments',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'payback_upgrade_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/v1.sqlite');
      final previous = _VersionOneDatabase(file);
      final old = PaybackRepository(previous);
      final a = await old.createFriend(name: 'Sam');
      final b = await old.createFriend(name: 'Pat');
      await old.saveSquad(
        name: 'Club',
        emoji: '🎾',
        color: 0xff059669,
        memberFriendIds: [a, b],
      );
      await old.savePurchase(
        PurchaseSaveInput(
          title: 'Court',
          totalMinor: 16800,
          myShareMinor: 4200,
          includeSelf: true,
          category: PurchaseCategory.other,
          splitMode: SplitMode.exact,
          purchaseDate: DateTime(2026, 1, 1),
          friendSharesMinor: {a: 8400, b: 4200},
        ),
      );
      await old.settleFriendFifo(friendId: a, amountMinor: 1000);
      await old.updateSettings(currencyCode: 'EUR', paymentDetails: 'Saved');
      final original = jsonDecode(await old.exportBackupJson()) as Map;
      await previous.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(upgraded.close);
      final restored = jsonDecode(
        await PaybackRepository(upgraded).exportBackupJson(),
      ) as Map;
      expect(restored..remove('exportedAt'), original..remove('exportedAt'));
      expect(
        await upgraded.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
    },
  );
}
