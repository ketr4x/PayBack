import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payback/core/constants/categories.dart';
import 'package:payback/core/constants/payment_methods.dart';
import 'package:payback/core/utils/split_calculator.dart';
import 'package:payback/data/database/app_database.dart';
import 'package:payback/data/models/domain_models.dart';
import 'package:payback/data/repositories/payback_repository.dart';

void main() {
  late AppDatabase db;
  late PaybackRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PaybackRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'creates friends, purchase, partial payments, undo, and FIFO settle',
    () async {
      final majaId = await repo.createFriend(name: 'Maja');
      final kubaId = await repo.createFriend(name: 'Kuba');

      final olderDate = DateTime(2026, 12, 1);
      final newerDate = DateTime(2026, 12, 10);

      final p1 = await repo.savePurchase(
        PurchaseSaveInput(
          title: 'Cinema Tickets',
          totalMinor: 12000,
          myShareMinor: 4000,
          includeSelf: true,
          category: PurchaseCategory.cinema,
          splitMode: SplitMode.equal,
          purchaseDate: olderDate,
          friendSharesMinor: {majaId: 4000, kubaId: 4000},
        ),
      );
      final p2 = await repo.savePurchase(
        PurchaseSaveInput(
          title: 'Pizza Night',
          totalMinor: 9000,
          myShareMinor: 3000,
          includeSelf: true,
          category: PurchaseCategory.food,
          splitMode: SplitMode.equal,
          purchaseDate: newerDate,
          friendSharesMinor: {majaId: 3000, kubaId: 3000},
        ),
      );

      var purchases = await repo.watchPurchases().first;
      expect(purchases.length, 2);

      // Partial payment on Maja's cinema ticket (15 zl of 40 zl)
      final cinema = purchases.firstWhere((p) => p.id == p1);
      final majaCinemaShare = cinema.shares.firstWhere(
        (s) => s.friend.id == majaId,
      );
      final payId = await repo.recordPayment(
        shareId: majaCinemaShare.id,
        amountMinor: 1500,
        method: PaymentMethod.cash,
      );

      purchases = await repo.watchPurchases().first;
      final afterPartial = purchases.firstWhere((p) => p.id == p1);
      final majaShareAfter = afterPartial.shares.firstWhere(
        (s) => s.friend.id == majaId,
      );
      expect(majaShareAfter.paidMinor, 1500);
      expect(majaShareAfter.remainingMinor, 2500);
      expect(majaShareAfter.isPartial, isTrue);

      // Undo that partial payment
      expect(payId, isNotNull);
      await repo.deletePayment(payId!);
      purchases = await repo.watchPurchases().first;
      expect(
        purchases
            .firstWhere((p) => p.id == p1)
            .shares
            .firstWhere((s) => s.friend.id == majaId)
            .paidMinor,
        0,
      );

      // FIFO bulk payment for Kuba: 50.00 zl should settle Cinema (40.00 zl)
      // and pay 10.00 zl towards Pizza (leaving 20.00 zl on Pizza).
      final bulk = await repo.settleFriendFifo(
        friendId: kubaId,
        amountMinor: 5000,
        method: PaymentMethod.blik,
      );
      expect(bulk.appliedMinor, 5000);
      expect(bulk.settledSharesCount, 1);

      purchases = await repo.watchPurchases().first;
      final kubaCinema = purchases
          .firstWhere((p) => p.id == p1)
          .shares
          .firstWhere((s) => s.friend.id == kubaId);
      final kubaPizza = purchases
          .firstWhere((p) => p.id == p2)
          .shares
          .firstWhere((s) => s.friend.id == kubaId);
      expect(kubaCinema.isSettled, isTrue);
      expect(kubaPizza.paidMinor, 1000);
      expect(kubaPizza.remainingMinor, 2000);

      // Undo entire FIFO batch cleanly
      await repo.deletePaymentBatch(bulk.batchId);
      purchases = await repo.watchPurchases().first;
      final kubaCinemaUndo = purchases
          .firstWhere((p) => p.id == p1)
          .shares
          .firstWhere((s) => s.friend.id == kubaId);
      expect(kubaCinemaUndo.isSettled, isFalse);
      expect(kubaCinemaUndo.paidMinor, 0);
    },
  );

  Future<ShareDetail> createShare() async {
    final id = await repo.createFriend(name: 'Alex');
    await repo.savePurchase(
      PurchaseSaveInput(
        title: 'Train',
        totalMinor: 1000,
        myShareMinor: 0,
        includeSelf: false,
        category: PurchaseCategory.trips,
        splitMode: SplitMode.equal,
        purchaseDate: DateTime(2026, 1, 1),
        friendSharesMinor: {id: 1000},
      ),
    );
    return (await repo.watchPurchases().first).single.shares.single;
  }

  test(
    'export, clear and restore a backup with a group and partial payment',
    () async {
      final share = await createShare();
      await repo.recordPayment(shareId: share.id, amountMinor: 500);
      await repo.saveSquad(
        name: 'Travel',
        emoji: '🚂',
        color: 0xff059669,
        memberFriendIds: [share.friend.id],
      );
      final friendsBefore = await repo.watchFriends().first;
      final purchasesBefore = await repo.watchPurchases().first;
      final squadsBefore = await repo.watchSquads().first;

      expect(purchasesBefore.single.remainingMinor, 500);

      final backupJson = await repo.exportBackupJson();
      await repo.clearAllData();
      expect((await repo.watchFriends().first), isEmpty);
      expect((await repo.watchPurchases().first), isEmpty);

      await repo.importBackupJson(backupJson);
      final friendsAfter = await repo.watchFriends().first;
      final purchasesAfter = await repo.watchPurchases().first;
      final squadsAfter = await repo.watchSquads().first;

      expect(friendsAfter.length, friendsBefore.length);
      expect(purchasesAfter.length, purchasesBefore.length);
      expect(squadsAfter.length, squadsBefore.length);
      expect(squadsAfter.single.members.single.id, share.friend.id);
      expect(purchasesAfter.single.remainingMinor, 500);

      // Incomplete backup must be rejected without wiping existing data
      await expectLater(
        repo.importBackupJson('{"app":"PayBack","schemaVersion":1}'),
        throwsFormatException,
      );
      expect((await repo.watchFriends().first).length, friendsBefore.length);
    },
  );

  test(
    'invalid totals and overpayment in backups leave the original intact',
    () async {
      final share = await createShare();
      await repo.recordPayment(shareId: share.id, amountMinor: 250);
      final json = await repo.exportBackupJson();
      for (final (table, field, amount) in [
        ('purchaseShares', 'shareMinor', 900),
        ('payments', 'amountMinor', 1001),
      ]) {
        final modified = jsonDecode(json);
        modified[table][0][field] = amount;
        await expectLater(
          repo.importBackupJson(jsonEncode(modified)),
          throwsFormatException,
        );
        expect((await repo.watchPurchases().first).single.remainingMinor, 750);
      }
    },
  );

  test(
    'settlement uses the latest payment date even if entered out of order',
    () async {
      final share = await createShare();
      final late = DateTime(2026, 1, 21);
      final early = DateTime(2026, 1, 4);
      await repo.recordPayment(
        shareId: share.id,
        amountMinor: 400,
        paidAt: late,
      );
      final id = await repo.recordPayment(
        shareId: share.id,
        amountMinor: 600,
        paidAt: early,
      );
      expect(
        (await repo.watchPurchases().first).single.shares.single.settledAt,
        late,
      );
      await repo.deletePayment(id!);
      await repo.settleFriendFifo(friendId: share.friend.id, paidAt: early);
      expect(
        (await repo.watchPurchases().first).single.shares.single.settledAt,
        late,
      );
    },
  );

  test(
    'deleting a friend removes their cents from each shared receipt line',
    () async {
      final a = await repo.createFriend(name: 'A');
      final b = await repo.createFriend(name: 'B');
      await repo.savePurchase(
        PurchaseSaveInput(
          title: 'Dinner',
          totalMinor: 1101,
          myShareMinor: 334,
          includeSelf: true,
          category: PurchaseCategory.food,
          splitMode: SplitMode.itemized,
          purchaseDate: DateTime(2026, 1, 1),
          friendSharesMinor: {a: 434, b: 333},
          items: [
            ItemizedLineInput(
              name: 'Main',
              amountMinor: 1001,
              assigneeIds: [kSelfParticipantId, a, b],
            ),
            ItemizedLineInput(
              name: 'Extra',
              amountMinor: 100,
              assigneeIds: [a],
            ),
          ],
        ),
      );
      await repo.deleteFriend(a);
      final p = (await repo.watchPurchases().first).single;
      expect(p.totalMinor, 667);
      expect(p.items.single.amountMinor, 667);
      expect(p.items.single.assigneeIds, [kSelfParticipantId, b]);
      expect(p.shares.single.shareMinor, 333);
    },
  );

  test(
    'simultaneous watchPurchases and watchSquads streams both emit updates',
    () async {
      final purchaseEvents = <int>[];
      final squadEvents = <int>[];

      final sub1 = repo.watchPurchases().listen(
        (p) => purchaseEvents.add(p.length),
      );
      final sub2 = repo.watchSquads().listen((s) => squadEvents.add(s.length));

      await Future<void>.delayed(const Duration(milliseconds: 80));
      final fId = await repo.createFriend(name: 'Alex');
      await repo.saveSquad(
        name: 'Movie Crew',
        emoji: '🎬',
        color: 0xFF059669,
        memberFriendIds: [fId],
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(squadEvents.last, 1);

      await repo.savePurchase(
        PurchaseSaveInput(
          title: 'Tickets',
          totalMinor: 5000,
          myShareMinor: 2500,
          includeSelf: true,
          category: PurchaseCategory.cinema,
          splitMode: SplitMode.equal,
          purchaseDate: DateTime(2026, 12, 20),
          friendSharesMinor: {fId: 2500},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(purchaseEvents.last, 1);

      await sub1.cancel();
      await sub2.cancel();
    },
  );

  test('repository protects recorded payments on purchase edit and reconciles friend deletion', () async {
    final f1 = await repo.createFriend(name: 'Maja');
    final f2 = await repo.createFriend(name: 'Kuba');

    final pId = await repo.savePurchase(
      PurchaseSaveInput(
        title: 'Dinner',
        totalMinor: 9000,
        myShareMinor: 3000,
        includeSelf: true,
        category: PurchaseCategory.food,
        splitMode: SplitMode.equal,
        purchaseDate: DateTime(2026, 12, 15),
        friendSharesMinor: {f1: 3000, f2: 3000},
      ),
    );
    final purchase = (await repo.watchPurchases().first).first;
    final majaShare = purchase.shares.firstWhere((s) => s.friend.id == f1);
    await repo.recordPayment(shareId: majaShare.id, amountMinor: 2000);

    // Lowering Maja's share below 2000 must throw StateError
    await expectLater(
      repo.savePurchase(
        PurchaseSaveInput(
          id: pId,
          title: 'Dinner',
          totalMinor: 7000,
          myShareMinor: 3000,
          includeSelf: true,
          category: PurchaseCategory.food,
          splitMode: SplitMode.exact,
          purchaseDate: DateTime(2026, 12, 15),
          friendSharesMinor: {f1: 1000, f2: 3000},
        ),
      ),
      throwsStateError,
    );

    // Deleting Kuba reconciles totalMinor from 9000 -> 6000
    await repo.deleteFriend(f2);
    final updated = (await repo.watchPurchases().first).first;
    expect(updated.totalMinor, 6000);
    expect(updated.shares.length, 1);
    expect(updated.shares.first.friend.id, f1);
  });
}
