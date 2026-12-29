import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/avatar_colors.dart';
import '../../core/constants/categories.dart';
import '../../core/constants/payment_methods.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/split_calculator.dart';
import '../database/app_database.dart';
import '../models/domain_models.dart';

class PaybackRepository {
  PaybackRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  // ---------------------------------------------------------------------------
  // SETTINGS
  // ---------------------------------------------------------------------------

  Stream<AppSettingsData> watchSettings() {
    return (_db.select(_db.appSettingsTable)..where((t) => t.id.equals(1)))
        .watchSingleOrNull()
        .map((row) {
      if (row == null) return const AppSettingsData();
      return AppSettingsData(
        currencyCode: row.currencyCode,
        themeMode: _parseThemeMode(row.themeMode),
        paymentDetails: row.paymentDetails,
        defaultIncludeSelf: row.defaultIncludeSelf,
        onboardingDismissed: row.onboardingDismissed,
      );
    });
  }

  Future<AppSettingsData> getSettings() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.id.equals(1)))
        .getSingleOrNull();
    if (row == null) return const AppSettingsData();
    return AppSettingsData(
      currencyCode: row.currencyCode,
      themeMode: _parseThemeMode(row.themeMode),
      paymentDetails: row.paymentDetails,
      defaultIncludeSelf: row.defaultIncludeSelf,
      onboardingDismissed: row.onboardingDismissed,
    );
  }

  /// Updates only the provided settings columns atomically to avoid races
  /// between rapid independent updates.
  Future<void> updateSettings({
    String? currencyCode,
    ThemeMode? themeMode,
    String? paymentDetails,
    bool? defaultIncludeSelf,
    bool? onboardingDismissed,
  }) async {
    await _db.transaction(() async {
      await _db.into(_db.appSettingsTable).insert(
            AppSettingsTableCompanion.insert(id: const Value(1)),
            mode: InsertMode.insertOrIgnore,
          );
      await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
          .write(
        AppSettingsTableCompanion(
          currencyCode:
              currencyCode != null ? Value(currencyCode) : const Value.absent(),
          themeMode: themeMode != null
              ? Value(_themeModeToString(themeMode))
              : const Value.absent(),
          paymentDetails: paymentDetails != null
              ? Value(paymentDetails)
              : const Value.absent(),
          defaultIncludeSelf: defaultIncludeSelf != null
              ? Value(defaultIncludeSelf)
              : const Value.absent(),
          onboardingDismissed: onboardingDismissed != null
              ? Value(onboardingDismissed)
              : const Value.absent(),
        ),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // FRIENDS
  // ---------------------------------------------------------------------------

  Stream<List<Friend>> watchFriends() {
    return (_db.select(_db.friends)
          ..orderBy([(t) => OrderingTerm.asc(t.name.lower())]))
        .watch();
  }

  Future<String> createFriend({
    required String name,
    String? handle,
    String? note,
    int? avatarColor,
    String? emoji,
  }) async {
    final id = _uuid.v4();
    final existingCount =
        await _db.select(_db.friends).get().then((l) => l.length);
    final color = avatarColor ??
        kAvatarColorValues[existingCount % kAvatarColorValues.length];
    await _db.into(_db.friends).insert(
          FriendsCompanion.insert(
            id: id,
            name: name.trim(),
            handle: Value(_nullIfEmpty(handle)),
            note: Value(_nullIfEmpty(note)),
            avatarColor: color,
            emoji: Value(_nullIfEmpty(emoji)),
            createdAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<void> updateFriend({
    required String id,
    required String name,
    String? handle,
    String? note,
    required int avatarColor,
    String? emoji,
  }) async {
    await (_db.update(_db.friends)..where((t) => t.id.equals(id))).write(
      FriendsCompanion(
        name: Value(name.trim()),
        handle: Value(_nullIfEmpty(handle)),
        note: Value(_nullIfEmpty(note)),
        avatarColor: Value(avatarColor),
        emoji: Value(_nullIfEmpty(emoji)),
      ),
    );
  }

  /// Deletes a friend and reconciles all purchases & itemized assignments
  /// transactionally so no dangling friend IDs or distorted purchase totals
  /// remain in the database.
  Future<void> deleteFriend(String id) async {
    await _db.transaction(() async {
      final friendShares = await (_db.select(_db.purchaseShares)
            ..where((t) => t.friendId.equals(id)))
          .get();

      for (final share in friendShares) {
        final purchase = await (_db.select(_db.purchases)
              ..where((t) => t.id.equals(share.purchaseId)))
            .getSingleOrNull();
        if (purchase == null) continue;

        final allSharesForPurchase = await (_db.select(_db.purchaseShares)
              ..where((t) => t.purchaseId.equals(purchase.id)))
            .get();
        final remainingOtherShares =
            allSharesForPurchase.where((s) => s.friendId != id).toList();

        // If this friend was the only debtor on the purchase, remove the
        // orphaned purchase entirely so it does not appear falsely settled.
        if (remainingOtherShares.isEmpty) {
          await (_db.delete(_db.purchases)
                ..where((t) => t.id.equals(purchase.id)))
              .go();
          continue;
        }

        // Otherwise subtract this friend's share from totalMinor and clean up
        // any itemized receipt assignees referencing the deleted friend.
        final adjustedTotal =
            (purchase.totalMinor - share.shareMinor).clamp(0, purchase.totalMinor);
        await (_db.update(_db.purchases)..where((t) => t.id.equals(purchase.id)))
            .write(PurchasesCompanion(totalMinor: Value(adjustedTotal)));

        final items = await (_db.select(_db.purchaseItems)
              ..where((t) => t.purchaseId.equals(purchase.id)))
            .get();
        for (final item in items) {
          final decoded = _decodeStringList(item.assigneeIdsJson);
          if (decoded.contains(id)) {
            final filtered = decoded.where((a) => a != id).toList();
            if (filtered.isEmpty) {
              await (_db.delete(_db.purchaseItems)
                    ..where((t) => t.id.equals(item.id)))
                  .go();
            } else {
              await (_db.update(_db.purchaseItems)
                    ..where((t) => t.id.equals(item.id)))
                  .write(
                PurchaseItemsCompanion(
                  assigneeIdsJson: Value(jsonEncode(filtered)),
                ),
              );
            }
          }
        }
      }

      await (_db.delete(_db.friends)..where((t) => t.id.equals(id))).go();
    });
  }

  // ---------------------------------------------------------------------------
  // SQUADS (SAVED FRIEND GROUPS)
  // ---------------------------------------------------------------------------

  Stream<List<SquadWithMembers>> watchSquads() {
    // Distinct SQL string ensures Drift does not share StreamQueryStore cache
    // entries with watchPurchases().
    final query = _db.customSelect(
      'SELECT 1 AS squads_trigger',
      readsFrom: {_db.squads, _db.squadMembers, _db.friends},
    );
    return query.watch().asyncMap((_) => _loadSquads());
  }

  Future<List<SquadWithMembers>> _loadSquads() async {
    final squads = await (_db.select(_db.squads)
          ..orderBy([(t) => OrderingTerm.asc(t.name.lower())]))
        .get();
    final members = await _db.select(_db.squadMembers).get();
    final friends = await _db.select(_db.friends).get();
    final friendMap = {for (final f in friends) f.id: f};

    final membersBySquad = <String, List<Friend>>{};
    for (final m in members) {
      final friend = friendMap[m.friendId];
      if (friend != null) {
        membersBySquad.putIfAbsent(m.squadId, () => []).add(friend);
      }
    }

    return squads.map((squad) {
      final memberFriends = (membersBySquad[squad.id] ?? <Friend>[])
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return SquadWithMembers(squad: squad, members: memberFriends);
    }).toList();
  }

  Future<String> saveSquad({
    String? id,
    required String name,
    required String emoji,
    required int color,
    required List<String> memberFriendIds,
  }) async {
    final squadId = id ?? _uuid.v4();
    await _db.transaction(() async {
      if (id == null) {
        await _db.into(_db.squads).insert(
              SquadsCompanion.insert(
                id: squadId,
                name: name.trim(),
                emoji: Value(emoji.trim().isEmpty ? '👥' : emoji.trim()),
                color: color,
                createdAt: DateTime.now(),
              ),
            );
      } else {
        await (_db.update(_db.squads)..where((t) => t.id.equals(squadId))).write(
          SquadsCompanion(
            name: Value(name.trim()),
            emoji: Value(emoji.trim().isEmpty ? '👥' : emoji.trim()),
            color: Value(color),
          ),
        );
        await (_db.delete(_db.squadMembers)
              ..where((t) => t.squadId.equals(squadId)))
            .go();
      }
      for (final friendId in memberFriendIds.toSet()) {
        await _db.into(_db.squadMembers).insert(
              SquadMembersCompanion.insert(
                squadId: squadId,
                friendId: friendId,
              ),
            );
      }
    });
    return squadId;
  }

  Future<void> deleteSquad(String id) async {
    await (_db.delete(_db.squads)..where((t) => t.id.equals(id))).go();
  }

  // ---------------------------------------------------------------------------
  // PURCHASES & SHARES
  // ---------------------------------------------------------------------------

  Stream<List<PurchaseDetail>> watchPurchases() {
    // Distinct SQL string ensures Drift does not share StreamQueryStore cache
    // entries with watchSquads().
    final trigger = _db.customSelect(
      'SELECT 1 AS purchases_trigger',
      readsFrom: {
        _db.purchases,
        _db.purchaseShares,
        _db.purchaseItems,
        _db.payments,
        _db.friends,
      },
    );
    return trigger.watch().asyncMap((_) => _loadAllPurchaseDetails());
  }

  Future<List<PurchaseDetail>> _loadAllPurchaseDetails() async {
    final purchases = await (_db.select(_db.purchases)
          ..orderBy([
            (t) => OrderingTerm.desc(t.purchaseDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .get();
    final friends = await _db.select(_db.friends).get();
    final shares = await _db.select(_db.purchaseShares).get();
    final items = await (_db.select(_db.purchaseItems)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final payments = await (_db.select(_db.payments)
          ..orderBy([(t) => OrderingTerm.desc(t.paidAt)]))
        .get();

    final friendMap = {for (final f in friends) f.id: f};
    final purchaseMap = {for (final p in purchases) p.id: p};
    final shareMap = {for (final s in shares) s.id: s};

    final paymentsByShare = <String, List<PaymentRecord>>{};
    for (final p in payments) {
      final share = shareMap[p.shareId];
      final purchase = share != null ? purchaseMap[share.purchaseId] : null;
      paymentsByShare.putIfAbsent(p.shareId, () => []).add(
            PaymentRecord(
              id: p.id,
              shareId: p.shareId,
              friendId: p.friendId,
              amountMinor: p.amountMinor,
              method: PaymentMethod.fromId(p.methodId),
              paidAt: p.paidAt,
              note: p.note,
              batchId: p.batchId,
              purchaseTitle: purchase?.title,
              purchaseId: purchase?.id,
            ),
          );
    }

    final sharesByPurchase = <String, List<ShareDetail>>{};
    for (final s in shares) {
      final friend = friendMap[s.friendId];
      final purchase = purchaseMap[s.purchaseId];
      if (friend == null || purchase == null) continue;
      final sharePayments = paymentsByShare[s.id] ?? const [];
      final paidMinor =
          sharePayments.fold<int>(0, (sum, pay) => sum + pay.amountMinor);
      sharesByPurchase.putIfAbsent(s.purchaseId, () => []).add(
            ShareDetail(
              id: s.id,
              purchaseId: s.purchaseId,
              friend: friend,
              shareMinor: s.shareMinor,
              paidMinor: paidMinor,
              payments: sharePayments,
              weight: s.weight,
              settledAt: s.settledAt,
              purchaseTitle: purchase.title,
              purchaseDate: purchase.purchaseDate,
              purchaseCreatedAt: purchase.createdAt,
              purchaseDueDate: purchase.dueDate,
              purchaseCategory: PurchaseCategory.fromId(purchase.categoryId),
            ),
          );
    }

    final itemsByPurchase = <String, List<PurchaseItemModel>>{};
    for (final item in items) {
      final decoded = _decodeStringList(item.assigneeIdsJson);
      itemsByPurchase.putIfAbsent(item.purchaseId, () => []).add(
            PurchaseItemModel(
              id: item.id,
              name: item.name,
              amountMinor: item.amountMinor,
              assigneeIds: decoded,
              sortOrder: item.sortOrder,
            ),
          );
    }

    return purchases.map((p) {
      final pShares = (sharesByPurchase[p.id] ?? [])
        ..sort((a, b) =>
            a.friend.name.toLowerCase().compareTo(b.friend.name.toLowerCase()));
      return PurchaseDetail(
        id: p.id,
        title: p.title,
        totalMinor: p.totalMinor,
        myShareMinor: p.myShareMinor,
        myWeight: p.myWeight,
        includeSelf: p.includeSelf,
        category: PurchaseCategory.fromId(p.categoryId),
        splitMode: SplitMode.fromId(p.splitMode),
        purchaseDate: p.purchaseDate,
        dueDate: p.dueDate,
        location: p.location,
        notes: p.notes,
        createdAt: p.createdAt,
        shares: pShares,
        items: itemsByPurchase[p.id] ?? const [],
      );
    }).toList();
  }

  Future<String> savePurchase(PurchaseSaveInput input) async {
    final purchaseId = input.id ?? _uuid.v4();
    await _db.transaction(() async {
      // Repository-level payment integrity check on edits:
      // prevent removing a friend with recorded payments or shrinking a share
      // below what that friend has already paid.
      final existingShares = input.id == null
          ? const <PurchaseShare>[]
          : await (_db.select(_db.purchaseShares)
                ..where((t) => t.purchaseId.equals(purchaseId)))
              .get();

      final paidByShareId = <String, int>{};
      for (final existing in existingShares) {
        final existingPayments = await (_db.select(_db.payments)
              ..where((t) => t.shareId.equals(existing.id)))
            .get();
        final paid = existingPayments.fold<int>(0, (s, p) => s + p.amountMinor);
        paidByShareId[existing.id] = paid;

        final newShareMinor = input.friendSharesMinor[existing.friendId];
        if (newShareMinor == null && paid > 0) {
          throw StateError(
            'Cannot remove a participant who already has recorded payments.',
          );
        }
        if (newShareMinor != null && paid > newShareMinor) {
          throw StateError(
            'Cannot lower a participant\'s share below the amount already paid.',
          );
        }
      }

      if (input.id == null) {
        await _db.into(_db.purchases).insert(
              PurchasesCompanion.insert(
                id: purchaseId,
                title: input.title.trim(),
                totalMinor: input.totalMinor,
                myShareMinor: Value(input.myShareMinor),
                myWeight: Value(input.myWeight),
                includeSelf: Value(input.includeSelf),
                categoryId: Value(input.category.id),
                splitMode: Value(input.splitMode.id),
                purchaseDate: input.purchaseDate,
                dueDate: Value(input.dueDate),
                location: Value(_nullIfEmpty(input.location)),
                notes: Value(_nullIfEmpty(input.notes)),
                createdAt: DateTime.now(),
              ),
            );
      } else {
        await (_db.update(_db.purchases)..where((t) => t.id.equals(purchaseId)))
            .write(
          PurchasesCompanion(
            title: Value(input.title.trim()),
            totalMinor: Value(input.totalMinor),
            myShareMinor: Value(input.myShareMinor),
            myWeight: Value(input.myWeight),
            includeSelf: Value(input.includeSelf),
            categoryId: Value(input.category.id),
            splitMode: Value(input.splitMode.id),
            purchaseDate: Value(input.purchaseDate),
            dueDate: Value(input.dueDate),
            location: Value(_nullIfEmpty(input.location)),
            notes: Value(_nullIfEmpty(input.notes)),
          ),
        );
      }

      final existingByFriend = {for (final s in existingShares) s.friendId: s};

      for (final existing in existingShares) {
        if (!input.friendSharesMinor.containsKey(existing.friendId)) {
          await (_db.delete(_db.purchaseShares)
                ..where((t) => t.id.equals(existing.id)))
              .go();
        }
      }

      for (final entry in input.friendSharesMinor.entries) {
        final friendId = entry.key;
        final shareMinor = entry.value;
        final weight = input.friendWeights[friendId];
        final existing = existingByFriend[friendId];
        if (existing != null) {
          final paid = paidByShareId[existing.id] ?? 0;
          final settledAt = paid >= shareMinor
              ? (existing.settledAt ?? DateTime.now())
              : null;
          await (_db.update(_db.purchaseShares)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            PurchaseSharesCompanion(
              shareMinor: Value(shareMinor),
              weight: Value(weight),
              settledAt: Value(settledAt),
            ),
          );
        } else {
          await _db.into(_db.purchaseShares).insert(
                PurchaseSharesCompanion.insert(
                  id: _uuid.v4(),
                  purchaseId: purchaseId,
                  friendId: friendId,
                  shareMinor: shareMinor,
                  weight: Value(weight),
                  settledAt: Value(shareMinor == 0 ? DateTime.now() : null),
                ),
              );
        }
      }

      // Replace itemized lines.
      await (_db.delete(_db.purchaseItems)
            ..where((t) => t.purchaseId.equals(purchaseId)))
          .go();
      for (var i = 0; i < input.items.length; i++) {
        final item = input.items[i];
        await _db.into(_db.purchaseItems).insert(
              PurchaseItemsCompanion.insert(
                id: _uuid.v4(),
                purchaseId: purchaseId,
                name: item.name.trim(),
                amountMinor: item.amountMinor,
                assigneeIdsJson: jsonEncode(item.assigneeIds),
                sortOrder: Value(i),
              ),
            );
      }
    });
    return purchaseId;
  }

  Future<void> deletePurchase(String purchaseId) async {
    await (_db.delete(_db.purchases)..where((t) => t.id.equals(purchaseId)))
        .go();
  }

  // ---------------------------------------------------------------------------
  // PAYMENTS (FULL, PARTIAL, UNDO, BULK FIFO SETTLE)
  // ---------------------------------------------------------------------------

  /// Records a single payment (full or partial) against a specific share.
  /// Returns the created payment ID (for undo), or `null` if the share was
  /// already settled and nothing was recorded.
  Future<String?> recordPayment({
    required String shareId,
    required int amountMinor,
    PaymentMethod method = PaymentMethod.blik,
    String? note,
    DateTime? paidAt,
    String? batchId,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('Payment amount must be greater than zero.');
    }
    final paymentId = _uuid.v4();
    final timestamp = paidAt ?? DateTime.now();
    var inserted = false;

    await _db.transaction(() async {
      final share = await (_db.select(_db.purchaseShares)
            ..where((t) => t.id.equals(shareId)))
          .getSingleOrNull();
      if (share == null) return;

      final existingPayments = await (_db.select(_db.payments)
            ..where((t) => t.shareId.equals(shareId)))
          .get();
      final alreadyPaid =
          existingPayments.fold<int>(0, (sum, p) => sum + p.amountMinor);
      final remaining =
          (share.shareMinor - alreadyPaid).clamp(0, share.shareMinor);
      if (remaining == 0) {
        return;
      }
      final applied = amountMinor > remaining ? remaining : amountMinor;

      await _db.into(_db.payments).insert(
            PaymentsCompanion.insert(
              id: paymentId,
              shareId: shareId,
              friendId: share.friendId,
              amountMinor: applied,
              methodId: Value(method.id),
              note: Value(_nullIfEmpty(note)),
              paidAt: timestamp,
              batchId: Value(batchId),
            ),
          );
      inserted = true;

      final newTotalPaid = alreadyPaid + applied;
      if (newTotalPaid >= share.shareMinor) {
        await (_db.update(_db.purchaseShares)
              ..where((t) => t.id.equals(shareId)))
            .write(PurchaseSharesCompanion(settledAt: Value(timestamp)));
      }
    });

    return inserted ? paymentId : null;
  }

  /// Marks a share completely paid for its remaining amount.
  Future<String?> markSharePaid({
    required String shareId,
    PaymentMethod method = PaymentMethod.blik,
    String? note,
    DateTime? paidAt,
  }) async {
    final share = await (_db.select(_db.purchaseShares)
          ..where((t) => t.id.equals(shareId)))
        .getSingleOrNull();
    if (share == null) return null;
    final payments = await (_db.select(_db.payments)
          ..where((t) => t.shareId.equals(shareId)))
        .get();
    final paid = payments.fold<int>(0, (sum, p) => sum + p.amountMinor);
    final remaining = (share.shareMinor - paid).clamp(0, share.shareMinor);
    if (remaining <= 0) return null;
    return recordPayment(
      shareId: shareId,
      amountMinor: remaining,
      method: method,
      note: note,
      paidAt: paidAt,
    );
  }

  /// Deletes all payments for a share, resetting it back to unpaid.
  Future<void> markShareUnpaid(String shareId) async {
    await _db.transaction(() async {
      await (_db.delete(_db.payments)..where((t) => t.shareId.equals(shareId)))
          .go();
      await (_db.update(_db.purchaseShares)
            ..where((t) => t.id.equals(shareId)))
          .write(const PurchaseSharesCompanion(settledAt: Value(null)));
    });
  }

  /// Undoes a single payment by ID and updates the parent share's settled status.
  Future<void> deletePayment(String paymentId) async {
    await _db.transaction(() async {
      final payment = await (_db.select(_db.payments)
            ..where((t) => t.id.equals(paymentId)))
          .getSingleOrNull();
      if (payment == null) return;
      await (_db.delete(_db.payments)..where((t) => t.id.equals(paymentId)))
          .go();
      await _recomputeShareSettledAt(payment.shareId);
    });
  }

  /// Undoes an entire FIFO bulk payment batch.
  Future<void> deletePaymentBatch(String batchId) async {
    await _db.transaction(() async {
      final batchPayments = await (_db.select(_db.payments)
            ..where((t) => t.batchId.equals(batchId)))
          .get();
      final affectedShareIds = batchPayments.map((p) => p.shareId).toSet();
      await (_db.delete(_db.payments)..where((t) => t.batchId.equals(batchId)))
          .go();
      for (final shareId in affectedShareIds) {
        await _recomputeShareSettledAt(shareId);
      }
    });
  }

  /// Applies a bulk payment from a friend FIFO across their oldest unpaid shares.
  /// If [amountMinor] is null, settles ALL unpaid shares for this friend.
  Future<BulkPaymentResult> settleFriendFifo({
    required String friendId,
    int? amountMinor,
    PaymentMethod method = PaymentMethod.blik,
    String? note,
    DateTime? paidAt,
  }) async {
    if (amountMinor != null && amountMinor <= 0) {
      throw ArgumentError('Bulk payment amount must be greater than zero.');
    }

    final batchId = _uuid.v4();
    final timestamp = paidAt ?? DateTime.now();
    final createdIds = <String>[];
    var appliedMinor = 0;
    var settledSharesCount = 0;

    await _db.transaction(() async {
      final shares = await (_db.select(_db.purchaseShares)
            ..where((t) => t.friendId.equals(friendId)))
          .get();
      final purchases = await _db.select(_db.purchases).get();
      final purchaseById = {for (final p in purchases) p.id: p};
      final existingPayments = await (_db.select(_db.payments)
            ..where((t) => t.friendId.equals(friendId)))
          .get();

      final paidByShare = <String, int>{};
      for (final pay in existingPayments) {
        paidByShare[pay.shareId] =
            (paidByShare[pay.shareId] ?? 0) + pay.amountMinor;
      }

      // Build list of unpaid shares sorted deterministically:
      // oldest purchaseDate, then createdAt, then share ID.
      final unpaid = shares
          .map((s) {
            final paid = paidByShare[s.id] ?? 0;
            final remaining = (s.shareMinor - paid).clamp(0, s.shareMinor);
            final p = purchaseById[s.purchaseId];
            return (
              share: s,
              remaining: remaining,
              purchaseDate: p?.purchaseDate ?? DateTime(2000),
              createdAt: p?.createdAt ?? DateTime(2000),
            );
          })
          .where((item) => item.remaining > 0)
          .toList()
        ..sort((a, b) => _compareFifo(
              a.purchaseDate,
              a.createdAt,
              a.share.id,
              b.purchaseDate,
              b.createdAt,
              b.share.id,
            ));

      final totalOwed = unpaid.fold<int>(0, (sum, u) => sum + u.remaining);
      var budget = amountMinor ?? totalOwed;

      for (final item in unpaid) {
        if (budget <= 0) break;
        final payNow = budget >= item.remaining ? item.remaining : budget;
        final payId = _uuid.v4();
        await _db.into(_db.payments).insert(
              PaymentsCompanion.insert(
                id: payId,
                shareId: item.share.id,
                friendId: friendId,
                amountMinor: payNow,
                methodId: Value(method.id),
                note: Value(_nullIfEmpty(note)),
                paidAt: timestamp,
                batchId: Value(batchId),
              ),
            );
        createdIds.add(payId);
        appliedMinor += payNow;
        budget -= payNow;

        if (payNow >= item.remaining) {
          settledSharesCount++;
          await (_db.update(_db.purchaseShares)
                ..where((t) => t.id.equals(item.share.id)))
              .write(PurchaseSharesCompanion(settledAt: Value(timestamp)));
        }
      }
    });

    final unapplied = amountMinor == null
        ? 0
        : (amountMinor - appliedMinor).clamp(0, amountMinor);
    return BulkPaymentResult(
      batchId: batchId,
      appliedMinor: appliedMinor,
      unappliedMinor: unapplied,
      settledSharesCount: settledSharesCount,
      createdPaymentIds: createdIds,
    );
  }

  Future<void> _recomputeShareSettledAt(String shareId) async {
    final share = await (_db.select(_db.purchaseShares)
          ..where((t) => t.id.equals(shareId)))
        .getSingleOrNull();
    if (share == null) return;
    final remainingPayments = await (_db.select(_db.payments)
          ..where((t) => t.shareId.equals(shareId))
          ..orderBy([(t) => OrderingTerm.desc(t.paidAt)]))
        .get();
    final totalPaid =
        remainingPayments.fold<int>(0, (sum, p) => sum + p.amountMinor);
    final settledAt = totalPaid >= share.shareMinor
        ? (remainingPayments.firstOrNull?.paidAt ?? DateTime.now())
        : null;
    await (_db.update(_db.purchaseShares)..where((t) => t.id.equals(shareId)))
        .write(PurchaseSharesCompanion(settledAt: Value(settledAt)));
  }

  // ---------------------------------------------------------------------------
  // COMPUTED AGGREGATES (FRIEND SUMMARIES, FRIEND DETAIL, INSIGHTS)
  // ---------------------------------------------------------------------------

  static int _compareFifo(
    DateTime aDate,
    DateTime aCreated,
    String aId,
    DateTime bDate,
    DateTime bCreated,
    String bId,
  ) {
    final d = aDate.compareTo(bDate);
    if (d != 0) return d;
    final c = aCreated.compareTo(bCreated);
    if (c != 0) return c;
    return aId.compareTo(bId);
  }

  static List<FriendSummary> computeFriendSummaries(
    List<Friend> friends,
    List<PurchaseDetail> purchases,
  ) {
    final sharesByFriend = <String, List<ShareDetail>>{};
    for (final p in purchases) {
      for (final s in p.shares) {
        sharesByFriend.putIfAbsent(s.friend.id, () => []).add(s);
      }
    }

    final summaries = friends.map((friend) {
      final fShares = sharesByFriend[friend.id] ?? const [];
      var owed = 0;
      var paidLifetime = 0;
      var unpaidCount = 0;
      var hasOverdue = false;
      DateTime? oldestUnpaid;
      final paybackDaysList = <double>[];

      for (final s in fShares) {
        paidLifetime += s.paidMinor;
        if (!s.isSettled) {
          owed += s.remainingMinor;
          unpaidCount++;
          final pDate = s.purchaseDate;
          if (pDate != null &&
              (oldestUnpaid == null || pDate.isBefore(oldestUnpaid))) {
            oldestUnpaid = pDate;
          }
          if (DateHelpers.isOverdue(s.purchaseDueDate)) {
            hasOverdue = true;
          }
        } else if (s.shareMinor > 0 &&
            s.settledAt != null &&
            s.purchaseDate != null) {
          final hours = s.settledAt!.difference(s.purchaseDate!).inHours;
          paybackDaysList.add((hours / 24.0).clamp(0.0, 3650.0));
        }
      }

      final avgDays = paybackDaysList.isEmpty
          ? null
          : paybackDaysList.reduce((a, b) => a + b) / paybackDaysList.length;

      return FriendSummary(
        friend: friend,
        totalOwedMinor: owed,
        totalPaidLifetimeMinor: paidLifetime,
        unpaidSharesCount: unpaidCount,
        totalSharesCount: fShares.length,
        oldestUnpaidDate: oldestUnpaid,
        avgPaybackDays: avgDays,
        hasOverdue: hasOverdue,
      );
    }).toList();

    summaries.sort((a, b) {
      final owedCmp = b.totalOwedMinor.compareTo(a.totalOwedMinor);
      if (owedCmp != 0) return owedCmp;
      return a.friend.name.toLowerCase().compareTo(b.friend.name.toLowerCase());
    });
    return summaries;
  }

  static FriendDetailData? computeFriendDetail(
    String friendId,
    List<Friend> friends,
    List<PurchaseDetail> purchases,
  ) {
    final friend = friends.where((f) => f.id == friendId).firstOrNull;
    if (friend == null) return null;

    final summary = computeFriendSummaries([friend], purchases).first;
    final allShares = <ShareDetail>[];
    final allPayments = <PaymentRecord>[];

    for (final p in purchases) {
      for (final s in p.shares) {
        if (s.friend.id == friendId) {
          allShares.add(s);
          allPayments.addAll(s.payments);
        }
      }
    }

    final unpaid = allShares.where((s) => !s.isSettled).toList()
      ..sort((a, b) => _compareFifo(
            a.purchaseDate ?? DateTime(2000),
            a.purchaseCreatedAt ?? DateTime(2000),
            a.id,
            b.purchaseDate ?? DateTime(2000),
            b.purchaseCreatedAt ?? DateTime(2000),
            b.id,
          ));
    final settled = allShares.where((s) => s.isSettled).toList()
      ..sort((a, b) => (b.settledAt ?? b.purchaseDate ?? DateTime(2000))
          .compareTo(a.settledAt ?? a.purchaseDate ?? DateTime(2000)));
    allPayments.sort((a, b) => b.paidAt.compareTo(a.paidAt));

    return FriendDetailData(
      summary: summary,
      unpaidShares: unpaid,
      settledShares: settled,
      payments: allPayments,
    );
  }

  static InsightsData computeInsights(
    List<Friend> friends,
    List<PurchaseDetail> purchases, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    var totalFronted = 0;
    var totalOwedToMe = 0;
    var totalRecovered = 0;
    var totalExpectedFromFriends = 0;
    var activeCount = 0;

    final categoryTotals = <PurchaseCategory, int>{};
    final categoryCounts = <PurchaseCategory, int>{};
    final paybackDaysAll = <double>[];

    final months = List.generate(6, (i) {
      final offset = 5 - i;
      return DateTime(ref.year, ref.month - offset, 1);
    });
    final frontedByMonth = <String, int>{};
    final collectedByMonth = <String, int>{};

    String monthKey(DateTime d) => '${d.year}-${d.month}';

    for (final p in purchases) {
      totalFronted += p.totalMinor;
      totalExpectedFromFriends += p.totalOwedByFriendsMinor;
      totalOwedToMe += p.remainingMinor;
      totalRecovered += p.totalCollectedMinor;
      if (!p.isFullySettled) activeCount++;

      categoryTotals[p.category] =
          (categoryTotals[p.category] ?? 0) + p.totalMinor;
      categoryCounts[p.category] = (categoryCounts[p.category] ?? 0) + 1;

      final pKey = monthKey(p.purchaseDate);
      frontedByMonth[pKey] =
          (frontedByMonth[pKey] ?? 0) + p.totalOwedByFriendsMinor;

      for (final s in p.shares) {
        if (s.shareMinor > 0 && s.isSettled && s.settledAt != null) {
          final hours = s.settledAt!.difference(p.purchaseDate).inHours;
          paybackDaysAll.add((hours / 24.0).clamp(0.0, 3650.0));
        }
        for (final pay in s.payments) {
          final payKey = monthKey(pay.paidAt);
          collectedByMonth[payKey] =
              (collectedByMonth[payKey] ?? 0) + pay.amountMinor;
        }
      }
    }

    final monthly = months
        .map(
          (m) => MonthlyCashflow(
            month: m,
            frontedMinor: frontedByMonth[monthKey(m)] ?? 0,
            collectedMinor: collectedByMonth[monthKey(m)] ?? 0,
          ),
        )
        .toList();

    final categories = categoryTotals.entries
        .map(
          (e) => CategoryBreakdown(
            category: e.key,
            totalMinor: e.value,
            purchaseCount: categoryCounts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));

    final friendSummaries = computeFriendSummaries(friends, purchases);
    final friendStats = friendSummaries
        .where((fs) => fs.totalSharesCount > 0)
        .map(
          (fs) => FriendPaybackStat(
            friend: fs.friend,
            avgPaybackDays: fs.avgPaybackDays,
            settledCount: fs.totalSharesCount - fs.unpaidSharesCount,
            totalPaidMinor: fs.totalPaidLifetimeMinor,
            currentlyOwedMinor: fs.totalOwedMinor,
          ),
        )
        .toList()
      ..sort((a, b) {
        if (a.avgPaybackDays == null && b.avgPaybackDays == null) {
          return b.totalPaidMinor.compareTo(a.totalPaidMinor);
        }
        if (a.avgPaybackDays == null) return 1;
        if (b.avgPaybackDays == null) return -1;
        return a.avgPaybackDays!.compareTo(b.avgPaybackDays!);
      });

    final recoveryRate = totalExpectedFromFriends <= 0
        ? 1.0
        : (totalRecovered / totalExpectedFromFriends).clamp(0.0, 1.0);
    final overallAvg = paybackDaysAll.isEmpty
        ? null
        : paybackDaysAll.reduce((a, b) => a + b) / paybackDaysAll.length;

    return InsightsData(
      totalFrontedLifetimeMinor: totalFronted,
      totalOwedToMeMinor: totalOwedToMe,
      totalRecoveredMinor: totalRecovered,
      recoveryRate: recoveryRate,
      overallAvgPaybackDays: overallAvg,
      monthlyCashflow: monthly,
      categoryBreakdowns: categories,
      friendStats: friendStats,
      totalPurchasesCount: purchases.length,
      activePurchasesCount: activeCount,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON BACKUP EXPORT & STRICT IMPORT
  // ---------------------------------------------------------------------------

  Future<String> exportBackupJson() async {
    final friends = await _db.select(_db.friends).get();
    final squads = await _db.select(_db.squads).get();
    final squadMembers = await _db.select(_db.squadMembers).get();
    final purchases = await _db.select(_db.purchases).get();
    final items = await _db.select(_db.purchaseItems).get();
    final shares = await _db.select(_db.purchaseShares).get();
    final payments = await _db.select(_db.payments).get();
    final settings = await getSettings();

    final payload = {
      'schemaVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'PayBack',
      'settings': {
        'currencyCode': settings.currencyCode,
        'themeMode': _themeModeToString(settings.themeMode),
        'paymentDetails': settings.paymentDetails,
        'defaultIncludeSelf': settings.defaultIncludeSelf,
      },
      'friends': friends
          .map((f) => {
                'id': f.id,
                'name': f.name,
                'handle': f.handle,
                'note': f.note,
                'avatarColor': f.avatarColor,
                'emoji': f.emoji,
                'createdAt': f.createdAt.toIso8601String(),
              })
          .toList(),
      'squads': squads
          .map((s) => {
                'id': s.id,
                'name': s.name,
                'emoji': s.emoji,
                'color': s.color,
                'createdAt': s.createdAt.toIso8601String(),
              })
          .toList(),
      'squadMembers': squadMembers
          .map((m) => {'squadId': m.squadId, 'friendId': m.friendId})
          .toList(),
      'purchases': purchases
          .map((p) => {
                'id': p.id,
                'title': p.title,
                'totalMinor': p.totalMinor,
                'myShareMinor': p.myShareMinor,
                'myWeight': p.myWeight,
                'includeSelf': p.includeSelf,
                'categoryId': p.categoryId,
                'splitMode': p.splitMode,
                'purchaseDate': p.purchaseDate.toIso8601String(),
                'dueDate': p.dueDate?.toIso8601String(),
                'location': p.location,
                'notes': p.notes,
                'createdAt': p.createdAt.toIso8601String(),
              })
          .toList(),
      'purchaseItems': items
          .map((i) => {
                'id': i.id,
                'purchaseId': i.purchaseId,
                'name': i.name,
                'amountMinor': i.amountMinor,
                'assigneeIdsJson': i.assigneeIdsJson,
                'sortOrder': i.sortOrder,
              })
          .toList(),
      'purchaseShares': shares
          .map((s) => {
                'id': s.id,
                'purchaseId': s.purchaseId,
                'friendId': s.friendId,
                'shareMinor': s.shareMinor,
                'weight': s.weight,
                'settledAt': s.settledAt?.toIso8601String(),
              })
          .toList(),
      'payments': payments
          .map((p) => {
                'id': p.id,
                'shareId': p.shareId,
                'friendId': p.friendId,
                'amountMinor': p.amountMinor,
                'methodId': p.methodId,
                'note': p.note,
                'paidAt': p.paidAt.toIso8601String(),
                'batchId': p.batchId,
              })
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates the entire JSON backup payload before mutating the database,
  /// then replaces all records atomically inside a single transaction.
  Future<void> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup file must be a JSON object.');
    }
    if (decoded['app'] != 'PayBack' || decoded['schemaVersion'] != 1) {
      throw const FormatException(
        'Unsupported or invalid PayBack backup format.',
      );
    }

    // Require every exported collection to be explicitly present as a List.
    List<Map<String, dynamic>> requireObjectList(String key) {
      final raw = decoded[key];
      if (raw is! List) {
        throw FormatException('Backup is missing required "$key" list.');
      }
      return raw.map((item) {
        if (item is! Map<String, dynamic>) {
          throw FormatException('Invalid record inside "$key".');
        }
        return item;
      }).toList();
    }

    String requireId(Map<String, dynamic> m, String key, String entity) {
      final v = m[key];
      if (v is! String || v.trim().isEmpty) {
        throw FormatException('Missing or invalid "$key" in $entity.');
      }
      return v;
    }

    int requireNonNegativeInt(
        Map<String, dynamic> m, String key, String entity) {
      final v = m[key];
      if (v is! int || v < 0) {
        throw FormatException('Invalid non-negative integer "$key" in $entity.');
      }
      return v;
    }

    final friendsRaw = requireObjectList('friends');
    final squadsRaw = requireObjectList('squads');
    final squadMembersRaw = requireObjectList('squadMembers');
    final purchasesRaw = requireObjectList('purchases');
    final itemsRaw = requireObjectList('purchaseItems');
    final sharesRaw = requireObjectList('purchaseShares');
    final paymentsRaw = requireObjectList('payments');

    // Parse & validate all entities before touching the DB.
    final friendIds = <String>{};
    final friendsToInsert = <FriendsCompanion>[];
    for (final m in friendsRaw) {
      final id = requireId(m, 'id', 'friends');
      if (!friendIds.add(id)) {
        throw FormatException('Duplicate friend ID "$id".');
      }
      final name = requireId(m, 'name', 'friends');
      final avatarColor = m['avatarColor'];
      if (avatarColor is! int) {
        throw const FormatException('Invalid "avatarColor" in friends.');
      }
      friendsToInsert.add(
        FriendsCompanion.insert(
          id: id,
          name: name,
          handle: Value(m['handle'] as String?),
          note: Value(m['note'] as String?),
          avatarColor: avatarColor,
          emoji: Value(m['emoji'] as String?),
          createdAt: DateTime.parse(requireId(m, 'createdAt', 'friends')),
        ),
      );
    }

    final squadIds = <String>{};
    final squadsToInsert = <SquadsCompanion>[];
    for (final m in squadsRaw) {
      final id = requireId(m, 'id', 'squads');
      if (!squadIds.add(id)) {
        throw FormatException('Duplicate squad ID "$id".');
      }
      final name = requireId(m, 'name', 'squads');
      final color = m['color'];
      if (color is! int) {
        throw const FormatException('Invalid "color" in squads.');
      }
      squadsToInsert.add(
        SquadsCompanion.insert(
          id: id,
          name: name,
          emoji: Value((m['emoji'] as String?) ?? '👥'),
          color: color,
          createdAt: DateTime.parse(requireId(m, 'createdAt', 'squads')),
        ),
      );
    }

    final squadMemberKeys = <String>{};
    final squadMembersToInsert = <SquadMembersCompanion>[];
    for (final m in squadMembersRaw) {
      final squadId = requireId(m, 'squadId', 'squadMembers');
      final friendId = requireId(m, 'friendId', 'squadMembers');
      if (!squadIds.contains(squadId) || !friendIds.contains(friendId)) {
        throw const FormatException(
          'Squad member references an unknown squad or friend.',
        );
      }
      if (!squadMemberKeys.add('$squadId::$friendId')) continue;
      squadMembersToInsert.add(
        SquadMembersCompanion.insert(squadId: squadId, friendId: friendId),
      );
    }

    final purchaseIds = <String>{};
    final purchasesToInsert = <PurchasesCompanion>[];
    for (final m in purchasesRaw) {
      final id = requireId(m, 'id', 'purchases');
      if (!purchaseIds.add(id)) {
        throw FormatException('Duplicate purchase ID "$id".');
      }
      final title = requireId(m, 'title', 'purchases');
      final totalMinor = requireNonNegativeInt(m, 'totalMinor', 'purchases');
      final myShareMinor =
          requireNonNegativeInt(m, 'myShareMinor', 'purchases');
      final rawMyWeight = m['myWeight'];
      final myWeight = rawMyWeight == null
          ? null
          : (rawMyWeight is num && rawMyWeight.isFinite && rawMyWeight >= 0
              ? rawMyWeight.toDouble()
              : throw const FormatException('Invalid "myWeight" in purchases.'));
      purchasesToInsert.add(
        PurchasesCompanion.insert(
          id: id,
          title: title,
          totalMinor: totalMinor,
          myShareMinor: Value(myShareMinor),
          myWeight: Value(myWeight),
          includeSelf: Value((m['includeSelf'] as bool?) ?? true),
          categoryId: Value((m['categoryId'] as String?) ?? 'other'),
          splitMode: Value((m['splitMode'] as String?) ?? 'equal'),
          purchaseDate:
              DateTime.parse(requireId(m, 'purchaseDate', 'purchases')),
          dueDate: Value(
            m['dueDate'] != null
                ? DateTime.parse(m['dueDate'] as String)
                : null,
          ),
          location: Value(m['location'] as String?),
          notes: Value(m['notes'] as String?),
          createdAt: DateTime.parse(requireId(m, 'createdAt', 'purchases')),
        ),
      );
    }

    final itemsToInsert = <PurchaseItemsCompanion>[];
    for (final m in itemsRaw) {
      final id = requireId(m, 'id', 'purchaseItems');
      final purchaseId = requireId(m, 'purchaseId', 'purchaseItems');
      if (!purchaseIds.contains(purchaseId)) {
        throw const FormatException(
          'Purchase item references an unknown purchase.',
        );
      }
      final name = requireId(m, 'name', 'purchaseItems');
      final amountMinor =
          requireNonNegativeInt(m, 'amountMinor', 'purchaseItems');
      final assigneeJson = requireId(m, 'assigneeIdsJson', 'purchaseItems');
      final decodedAssignees = jsonDecode(assigneeJson);
      if (decodedAssignees is! List) {
        throw const FormatException(
          'Invalid "assigneeIdsJson" in purchaseItems.',
        );
      }
      for (final a in decodedAssignees) {
        if (a is! String ||
            (a != kSelfParticipantId && !friendIds.contains(a))) {
          throw const FormatException(
            'Purchase item assignee references an unknown participant.',
          );
        }
      }
      final sortOrder = m['sortOrder'];
      itemsToInsert.add(
        PurchaseItemsCompanion.insert(
          id: id,
          purchaseId: purchaseId,
          name: name,
          amountMinor: amountMinor,
          assigneeIdsJson: assigneeJson,
          sortOrder: Value(sortOrder is int ? sortOrder : 0),
        ),
      );
    }

    final shareFriendById = <String, String>{};
    final purchaseFriendPairs = <String>{};
    final sharesToInsert = <PurchaseSharesCompanion>[];
    for (final m in sharesRaw) {
      final id = requireId(m, 'id', 'purchaseShares');
      final purchaseId = requireId(m, 'purchaseId', 'purchaseShares');
      final friendId = requireId(m, 'friendId', 'purchaseShares');
      if (!purchaseIds.contains(purchaseId) || !friendIds.contains(friendId)) {
        throw const FormatException(
          'Purchase share references an unknown purchase or friend.',
        );
      }
      if (shareFriendById.containsKey(id)) {
        throw FormatException('Duplicate share ID "$id".');
      }
      if (!purchaseFriendPairs.add('$purchaseId::$friendId')) {
        throw const FormatException(
          'Duplicate friend share found for the same purchase.',
        );
      }
      shareFriendById[id] = friendId;
      final shareMinor =
          requireNonNegativeInt(m, 'shareMinor', 'purchaseShares');
      final rawWeight = m['weight'];
      final weight = rawWeight == null
          ? null
          : (rawWeight is num && rawWeight.isFinite && rawWeight >= 0
              ? rawWeight.toDouble()
              : throw const FormatException(
                  'Invalid "weight" in purchaseShares.',
                ));
      sharesToInsert.add(
        PurchaseSharesCompanion.insert(
          id: id,
          purchaseId: purchaseId,
          friendId: friendId,
          shareMinor: shareMinor,
          weight: Value(weight),
          settledAt: Value(
            m['settledAt'] != null
                ? DateTime.parse(m['settledAt'] as String)
                : null,
          ),
        ),
      );
    }

    final paymentsToInsert = <PaymentsCompanion>[];
    for (final m in paymentsRaw) {
      final id = requireId(m, 'id', 'payments');
      final shareId = requireId(m, 'shareId', 'payments');
      final friendId = requireId(m, 'friendId', 'payments');
      final expectedFriendId = shareFriendById[shareId];
      if (expectedFriendId == null || expectedFriendId != friendId) {
        throw const FormatException(
          'Payment references an unknown share or mismatched friend.',
        );
      }
      final amountMinor = requireNonNegativeInt(m, 'amountMinor', 'payments');
      if (amountMinor <= 0) {
        throw const FormatException('Payment amount must be greater than zero.');
      }
      paymentsToInsert.add(
        PaymentsCompanion.insert(
          id: id,
          shareId: shareId,
          friendId: friendId,
          amountMinor: amountMinor,
          methodId: Value((m['methodId'] as String?) ?? 'blik'),
          note: Value(m['note'] as String?),
          paidAt: DateTime.parse(requireId(m, 'paidAt', 'payments')),
          batchId: Value(m['batchId'] as String?),
        ),
      );
    }

    final settingsMap = decoded['settings'];
    if (settingsMap != null && settingsMap is! Map<String, dynamic>) {
      throw const FormatException('Invalid "settings" object in backup.');
    }

    await _db.transaction(() async {
      await _clearTransactionalTables();

      if (settingsMap is Map<String, dynamic>) {
        await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
              AppSettingsTableCompanion(
                id: const Value(1),
                currencyCode:
                    Value((settingsMap['currencyCode'] as String?) ?? 'PLN'),
                themeMode:
                    Value((settingsMap['themeMode'] as String?) ?? 'system'),
                paymentDetails:
                    Value((settingsMap['paymentDetails'] as String?) ?? ''),
                defaultIncludeSelf:
                    Value((settingsMap['defaultIncludeSelf'] as bool?) ?? true),
                onboardingDismissed: const Value(true),
              ),
            );
      }

      for (final row in friendsToInsert) {
        await _db.into(_db.friends).insert(row);
      }
      for (final row in squadsToInsert) {
        await _db.into(_db.squads).insert(row);
      }
      for (final row in squadMembersToInsert) {
        await _db.into(_db.squadMembers).insert(row);
      }
      for (final row in purchasesToInsert) {
        await _db.into(_db.purchases).insert(row);
      }
      for (final row in itemsToInsert) {
        await _db.into(_db.purchaseItems).insert(row);
      }
      for (final row in sharesToInsert) {
        await _db.into(_db.purchaseShares).insert(row);
      }
      for (final row in paymentsToInsert) {
        await _db.into(_db.payments).insert(row);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // DEMO DATA SEEDER & RESET
  // ---------------------------------------------------------------------------

  Future<void> clearAllData() async {
    await _db.transaction(() async {
      await _clearTransactionalTables();
      await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
          .write(const AppSettingsTableCompanion(paymentDetails: Value('')));
    });
  }

  Future<void> _clearTransactionalTables() async {
    await _db.delete(_db.payments).go();
    await _db.delete(_db.purchaseShares).go();
    await _db.delete(_db.purchaseItems).go();
    await _db.delete(_db.purchases).go();
    await _db.delete(_db.squadMembers).go();
    await _db.delete(_db.squads).go();
    await _db.delete(_db.friends).go();
  }

  /// Populates realistic Polish/group-outing sample data in PLN so the app
  /// showcases every feature immediately (equal, itemized, shares, partial
  /// payments, overdue, settled history, squads, and multi-month insights).
  /// Leaves user payment details untouched so fake instructions are never sent.
  Future<void> seedDemoData() async {
    final now = DateTime.now();
    await _db.transaction(() async {
      await _clearTransactionalTables();

      final majaId = _uuid.v4();
      final kubaId = _uuid.v4();
      final olaId = _uuid.v4();
      final tomekId = _uuid.v4();
      final zosiaId = _uuid.v4();

      Future<void> addFriend(
        String id,
        String name,
        String handle,
        int color,
        String? emoji,
      ) async {
        await _db.into(_db.friends).insert(
              FriendsCompanion.insert(
                id: id,
                name: name,
                handle: Value(handle),
                avatarColor: color,
                emoji: Value(emoji),
                createdAt: now.subtract(const Duration(days: 90)),
              ),
            );
      }

      await addFriend(
          majaId, 'Maja Kowalska', '@maja.k', kAvatarColorValues[0], null);
      await addFriend(
          kubaId, 'Kuba Nowak', '+48 501 234 567', kAvatarColorValues[1], null);
      await addFriend(
          olaId, 'Ola Wiśniewska', '@ola.rev', kAvatarColorValues[5], null);
      await addFriend(tomekId, 'Tomek Zieliński', 'BLIK 602 987 111',
          kAvatarColorValues[3], null);
      await addFriend(
          zosiaId, 'Zosia Kamińska', '@zosia', kAvatarColorValues[2], null);

      // Squads
      final cinemaCrewId = _uuid.v4();
      final weekendSquadId = _uuid.v4();
      await _db.into(_db.squads).insert(
            SquadsCompanion.insert(
              id: cinemaCrewId,
              name: 'Cinema Crew',
              emoji: const Value('🎬'),
              color: kAvatarColorValues[2],
              createdAt: now.subtract(const Duration(days: 60)),
            ),
          );
      for (final fid in [majaId, kubaId, olaId]) {
        await _db.into(_db.squadMembers).insert(
              SquadMembersCompanion.insert(squadId: cinemaCrewId, friendId: fid),
            );
      }

      await _db.into(_db.squads).insert(
            SquadsCompanion.insert(
              id: weekendSquadId,
              name: 'Weekend Squad',
              emoji: const Value('🍕'),
              color: kAvatarColorValues[3],
              createdAt: now.subtract(const Duration(days: 45)),
            ),
          );
      for (final fid in [majaId, kubaId, tomekId, zosiaId]) {
        await _db.into(_db.squadMembers).insert(
              SquadMembersCompanion.insert(
                  squadId: weekendSquadId, friendId: fid),
            );
      }

      // 1) Active Cinema Purchase
      final p1Id = _uuid.v4();
      final p1Date = now.subtract(const Duration(days: 3));
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: p1Id,
              title: 'Dune: Messiah IMAX Tickets',
              totalMinor: 16800,
              myShareMinor: const Value(4200),
              includeSelf: const Value(true),
              categoryId: Value(PurchaseCategory.cinema.id),
              splitMode: Value(SplitMode.equal.id),
              purchaseDate: p1Date,
              dueDate: Value(now.add(const Duration(days: 4))),
              location: const Value('Cinema City IMAX'),
              notes: const Value('Row 9 center seats, bought online'),
              createdAt: p1Date,
            ),
          );
      final p1MajaShare = _uuid.v4();
      final p1KubaShare = _uuid.v4();
      final p1OlaShare = _uuid.v4();
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p1MajaShare,
            purchaseId: p1Id,
            friendId: majaId,
            shareMinor: 4200,
            settledAt: Value(now.subtract(const Duration(days: 2))),
          ));
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p1KubaShare,
            purchaseId: p1Id,
            friendId: kubaId,
            shareMinor: 4200,
          ));
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p1OlaShare,
            purchaseId: p1Id,
            friendId: olaId,
            shareMinor: 4200,
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            id: _uuid.v4(),
            shareId: p1MajaShare,
            friendId: majaId,
            amountMinor: 4200,
            methodId: Value(PaymentMethod.blik.id),
            paidAt: now.subtract(const Duration(days: 2)),
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            id: _uuid.v4(),
            shareId: p1OlaShare,
            friendId: olaId,
            amountMinor: 2000,
            methodId: Value(PaymentMethod.cash.id),
            note: const Value('Gave 20 zł cash at cinema'),
            paidAt: p1Date,
          ));

      // 2) Active Itemized Pizza & Craft Drinks
      final p2Id = _uuid.v4();
      final p2Date = now.subtract(const Duration(days: 6));
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: p2Id,
              title: 'Neapolitan Pizza & Drinks',
              totalMinor: 21500,
              myShareMinor: const Value(5500),
              includeSelf: const Value(true),
              categoryId: Value(PurchaseCategory.food.id),
              splitMode: Value(SplitMode.itemized.id),
              purchaseDate: p2Date,
              dueDate: Value(now.subtract(const Duration(days: 1))),
              location: const Value('Ciao a Tutti'),
              createdAt: p2Date,
            ),
          );
      await _db.into(_db.purchaseItems).insert(PurchaseItemsCompanion.insert(
            id: _uuid.v4(),
            purchaseId: p2Id,
            name: '3× Neapolitan Pizzas',
            amountMinor: 13500,
            assigneeIdsJson: jsonEncode([kSelfParticipantId, kubaId, tomekId]),
            sortOrder: const Value(0),
          ));
      await _db.into(_db.purchaseItems).insert(PurchaseItemsCompanion.insert(
            id: _uuid.v4(),
            purchaseId: p2Id,
            name: 'Truffle Fries & Focaccia',
            amountMinor: 4000,
            assigneeIdsJson:
                jsonEncode([kSelfParticipantId, kubaId, tomekId, zosiaId]),
            sortOrder: const Value(1),
          ));
      await _db.into(_db.purchaseItems).insert(PurchaseItemsCompanion.insert(
            id: _uuid.v4(),
            purchaseId: p2Id,
            name: '2× Aperol Spritz',
            amountMinor: 4000,
            assigneeIdsJson: jsonEncode([tomekId, zosiaId]),
            sortOrder: const Value(2),
          ));
      final p2ZosiaShare = _uuid.v4();
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: _uuid.v4(),
            purchaseId: p2Id,
            friendId: kubaId,
            shareMinor: 5500,
          ));
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: _uuid.v4(),
            purchaseId: p2Id,
            friendId: tomekId,
            shareMinor: 7500,
          ));
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p2ZosiaShare,
            purchaseId: p2Id,
            friendId: zosiaId,
            shareMinor: 3000,
            settledAt: Value(now.subtract(const Duration(days: 4))),
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            id: _uuid.v4(),
            shareId: p2ZosiaShare,
            friendId: zosiaId,
            amountMinor: 3000,
            methodId: Value(PaymentMethod.revolut.id),
            paidAt: now.subtract(const Duration(days: 4)),
          ));

      // 3) Active Concert Tickets (Shares mode — Tomek got 2 tickets!)
      final p3Id = _uuid.v4();
      final p3Date = now.subtract(const Duration(days: 10));
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: p3Id,
              title: 'Summer Festival Early-Bird Passes',
              totalMinor: 60000,
              myShareMinor: const Value(15000),
              myWeight: const Value(1.0),
              includeSelf: const Value(true),
              categoryId: Value(PurchaseCategory.tickets.id),
              splitMode: Value(SplitMode.shares.id),
              purchaseDate: p3Date,
              location: const Value('Going / eBilet'),
              notes: const Value('Tomek grabbed an extra ticket for his sister'),
              createdAt: p3Date,
            ),
          );
      final p3MajaShare = _uuid.v4();
      final p3TomekShare = _uuid.v4();
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p3MajaShare,
            purchaseId: p3Id,
            friendId: majaId,
            shareMinor: 15000,
            weight: const Value(1.0),
            settledAt: Value(now.subtract(const Duration(days: 8))),
          ));
      await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
            id: p3TomekShare,
            purchaseId: p3Id,
            friendId: tomekId,
            shareMinor: 30000,
            weight: const Value(2.0),
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            id: _uuid.v4(),
            shareId: p3MajaShare,
            friendId: majaId,
            amountMinor: 15000,
            methodId: Value(PaymentMethod.bankTransfer.id),
            paidAt: now.subtract(const Duration(days: 8)),
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            id: _uuid.v4(),
            shareId: p3TomekShare,
            friendId: tomekId,
            amountMinor: 15000,
            methodId: Value(PaymentMethod.blik.id),
            note: const Value('First ticket paid'),
            paidAt: now.subtract(const Duration(days: 5)),
          ));

      // 4) Settled historical purchase (last month)
      final p4Id = _uuid.v4();
      final p4Date = now.subtract(const Duration(days: 34));
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: p4Id,
              title: 'Zakopane Roadtrip Fuel & Parking',
              totalMinor: 36000,
              myShareMinor: const Value(9000),
              includeSelf: const Value(true),
              categoryId: Value(PurchaseCategory.trips.id),
              splitMode: Value(SplitMode.equal.id),
              purchaseDate: p4Date,
              createdAt: p4Date,
            ),
          );
      for (final entry in [
        (majaId, 1, PaymentMethod.blik),
        (kubaId, 5, PaymentMethod.bankTransfer),
        (olaId, 3, PaymentMethod.revolut),
      ]) {
        final sId = _uuid.v4();
        final paidAt = p4Date.add(Duration(days: entry.$2));
        await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
              id: sId,
              purchaseId: p4Id,
              friendId: entry.$1,
              shareMinor: 9000,
              settledAt: Value(paidAt),
            ));
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              id: _uuid.v4(),
              shareId: sId,
              friendId: entry.$1,
              amountMinor: 9000,
              methodId: Value(entry.$3.id),
              paidAt: paidAt,
            ));
      }

      // 5) Settled historical purchase (2 months ago)
      final p5Id = _uuid.v4();
      final p5Date = now.subtract(const Duration(days: 64));
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: p5Id,
              title: 'Vinyl Record Birthday Gift',
              totalMinor: 24000,
              myShareMinor: const Value(6000),
              includeSelf: const Value(true),
              categoryId: Value(PurchaseCategory.gifts.id),
              splitMode: Value(SplitMode.equal.id),
              purchaseDate: p5Date,
              createdAt: p5Date,
            ),
          );
      for (final entry in [
        (majaId, 2, PaymentMethod.blik),
        (zosiaId, 2, PaymentMethod.revolut),
        (tomekId, 7, PaymentMethod.bankTransfer),
      ]) {
        final sId = _uuid.v4();
        final paidAt = p5Date.add(Duration(days: entry.$2));
        await _db.into(_db.purchaseShares).insert(PurchaseSharesCompanion.insert(
              id: sId,
              purchaseId: p5Id,
              friendId: entry.$1,
              shareMinor: 6000,
              settledAt: Value(paidAt),
            ));
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              id: _uuid.v4(),
              shareId: sId,
              friendId: entry.$1,
              amountMinor: 6000,
              methodId: Value(entry.$3.id),
              paidAt: paidAt,
            ));
      }

      // Only mark onboarding dismissed; never overwrite user payment details.
      await _db.into(_db.appSettingsTable).insert(
            AppSettingsTableCompanion.insert(id: const Value(1)),
            mode: InsertMode.insertOrIgnore,
          );
      await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
          .write(
        const AppSettingsTableCompanion(onboardingDismissed: Value(true)),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  static List<String> _decodeStringList(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  static String? _nullIfEmpty(String? s) {
    final trimmed = s?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static ThemeMode _parseThemeMode(String raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static String _themeModeToString(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }
}
