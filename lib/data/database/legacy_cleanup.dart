part of 'app_database.dart';

// Version 1 used random IDs and no source marker. These SHA-256 digests of
// the original records allow exact comparisons without shipping the data.
// IDs are replaced with participant indices and dates with seconds since
// the original contacts' shared creation time. Each aggregate is independent
// so an edit or a new payment protects the entire affected purchase.
const _contacts = [
  '3528e66e10b0d4ebc8c275279e356d6e200f36109030c04840268ac8abb31fc5',
  '50cd16eec41a910126c0c32a2e5a92696d63a83585b5d68d284d35fd81c90463',
  '0709ac64597750fa9d9721a08a5854ec9b71a81716118a4d5b32ffbca9c6f66f',
  '79145204331cad4d2fd194079cb83d4311c443bbefbaeb29239f68daf4e6fa46',
  'fb4ecd55972f4e6c764a6f8aa7788ed3b8e57ed73c5e7cdaf44a5016d0dbf2ca',
];
const _groups = {
  'af652209d1e90f9ccb481de7239982da003704e72ca0898b1e055199568bc9e8',
  'e8c3911e5e407eafc16bd7a1962009e6ce69e5e3cc9cd48b64136f748b4b8a42',
};
const _receipts = {
  '0167168df13f601582785bd2f5a43ca9d0639bfc055b612de6f0ee0d2161e15b',
  '07980069d9bd8d5c2c1ce384641c41f19cc1ae67811b42e1768ebcff8cd7b1e4',
  '1a45d4ead8043e7c76d5a83b873c4e46af03027e34c5549ec0378acc755500f2',
  'b086cd93fe3c0374139841425cd4d42e1f48ff0e968722217924664e6af278fe',
  '26e3670fdfdb9d124f73ed76f1002c6e83aeddc7782c8c5c5c954a3e06ca65a6',
};

String _signature(List<Object?> fields) =>
    sha256.convert(utf8.encode(jsonEncode(fields))).toString();

Future<void> _removeLegacyExamples(AppDatabase db) async {
  final matches = <DateTime, Map<String, int>>{};
  for (final f in await db.select(db.friends).get()) {
    final index = _contacts.indexOf(
      _signature([f.name, f.handle, f.note, f.avatarColor, f.emoji]),
    );
    if (index >= 0) (matches[f.createdAt] ??= {})[f.id] = index;
  }

  for (final entry in matches.entries) {
    final ids = entry.value;
    final distinct = ids.values.toSet().length;
    if (distinct < 2 || distinct != ids.length) continue;
    int? offset(DateTime? date) => date?.difference(entry.key).inSeconds;

    var removedExample = false;
    final members = await db.select(db.squadMembers).get();
    for (final g in await db.select(db.squads).get()) {
      final people =
          members
              .where((m) => m.squadId == g.id)
              .map((m) => ids[m.friendId] ?? -2)
              .toList()
            ..sort();
      if (_groups.contains(
        _signature([g.name, g.emoji, g.color, offset(g.createdAt), people]),
      )) {
        await (db.delete(db.squads)..where((t) => t.id.equals(g.id))).go();
        removedExample = true;
      }
    }

    final shares = await db.select(db.purchaseShares).get();
    final candidateIds = shares
        .where((s) => ids.containsKey(s.friendId))
        .map((s) => s.purchaseId)
        .toSet();
    for (final p in await db.select(db.purchases).get()) {
      if (!candidateIds.contains(p.id) || p.createdAt != p.purchaseDate) {
        continue;
      }
      final parts = shares.where((s) => s.purchaseId == p.id).toList();
      if (parts.any((s) => !ids.containsKey(s.friendId))) continue;
      parts.sort((a, b) => ids[a.friendId]!.compareTo(ids[b.friendId]!));
      final payments = await (db.select(
        db.payments,
      )..where((t) => t.shareId.isIn(parts.map((s) => s.id)))).get();
      final items =
          await (db.select(db.purchaseItems)
                ..where((t) => t.purchaseId.equals(p.id))
                ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
              .get();
      final assignees = <String, List<dynamic>>{};
      for (final item in items) {
        try {
          final decoded = jsonDecode(item.assigneeIdsJson);
          if (decoded is List) assignees[item.id] = decoded;
        } on FormatException {
          // A malformed receipt cannot be an unchanged example.
        }
      }
      if (assignees.length != items.length) continue;
      final receipt = _signature([
        p.title,
        p.totalMinor,
        p.myShareMinor,
        p.myWeight,
        p.includeSelf,
        p.categoryId,
        p.splitMode,
        offset(p.purchaseDate),
        offset(p.dueDate),
        p.location,
        p.notes,
        offset(p.createdAt),
        [
          for (final s in parts)
            [
              ids[s.friendId],
              s.shareMinor,
              s.weight,
              offset(s.settledAt),
              [
                for (final pay in payments.where((v) => v.shareId == s.id))
                  [
                    pay.amountMinor,
                    pay.methodId,
                    pay.note,
                    offset(pay.paidAt),
                    pay.batchId,
                  ],
              ],
            ],
        ],
        [
          for (final item in items)
            [
              item.name,
              item.amountMinor,
              [
                for (final id in assignees[item.id]!)
                  id == '__SELF__' ? -1 : ids[id],
              ],
              item.sortOrder,
            ],
        ],
      ]);
      if (_receipts.contains(receipt)) {
        await (db.delete(db.purchases)..where((t) => t.id.equals(p.id))).go();
        removedExample = true;
      }
    }

    if (!removedExample && distinct != _contacts.length) continue;

    // Never cascade-delete a user's purchase or group through a contact.
    final inUse = <String>{
      for (final s in await db.select(db.purchaseShares).get()) s.friendId,
      for (final m in await db.select(db.squadMembers).get()) m.friendId,
      for (final p in await db.select(db.payments).get()) p.friendId,
    };
    final unused = ids.keys.where((id) => !inUse.contains(id));
    await (db.delete(db.friends)..where((t) => t.id.isIn(unused))).go();
    if ((await (db.select(db.friends)..limit(1)).get()).isEmpty) {
      // The old loader dismissed the getting-started tips.
      await (db.update(
        db.appSettingsTable,
      )..where((t) => t.id.equals(1))).write(
        const AppSettingsTableCompanion(onboardingDismissed: Value(false)),
      );
    }
  }
}
