import 'package:drift/drift.dart';

class Friends extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get handle => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get avatarColor => integer()();
  TextColumn get emoji => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Squads extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get emoji => text().withDefault(const Constant('👥'))();
  IntColumn get color => integer()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class SquadMembers extends Table {
  TextColumn get squadId =>
      text().references(Squads, #id, onDelete: KeyAction.cascade)();
  TextColumn get friendId =>
      text().references(Friends, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {squadId, friendId};
}

class Purchases extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get totalMinor => integer()();
  IntColumn get myShareMinor => integer().withDefault(const Constant(0))();
  RealColumn get myWeight => real().nullable()();
  BoolColumn get includeSelf => boolean().withDefault(const Constant(true))();
  TextColumn get categoryId => text().withDefault(const Constant('other'))();
  TextColumn get splitMode => text().withDefault(const Constant('equal'))();
  DateTimeColumn get purchaseDate => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get location => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class PurchaseItems extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseId =>
      text().references(Purchases, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get assigneeIdsJson => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class PurchaseShares extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseId =>
      text().references(Purchases, #id, onDelete: KeyAction.cascade)();
  TextColumn get friendId =>
      text().references(Friends, #id, onDelete: KeyAction.cascade)();
  IntColumn get shareMinor => integer()();
  RealColumn get weight => real().nullable()();
  DateTimeColumn get settledAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Payments extends Table {
  TextColumn get id => text()();
  TextColumn get shareId =>
      text().references(PurchaseShares, #id, onDelete: KeyAction.cascade)();
  TextColumn get friendId =>
      text().references(Friends, #id, onDelete: KeyAction.cascade)();
  IntColumn get amountMinor => integer()();
  TextColumn get methodId => text().withDefault(const Constant('blik'))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get paidAt => dateTime()();
  TextColumn get batchId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class AppSettingsTable extends Table {
  IntColumn get id => integer()();
  TextColumn get currencyCode => text().withDefault(const Constant('PLN'))();
  TextColumn get themeMode => text().withDefault(const Constant('system'))();
  TextColumn get paymentDetails => text().withDefault(const Constant(''))();
  BoolColumn get defaultIncludeSelf =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get onboardingDismissed =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
