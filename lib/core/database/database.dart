// Drift rewrites column self-references in CHECK expressions during generation.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

import 'operations_schema.dart';

part 'database.g.dart';

class Businesses extends Table {
  TextColumn get id => text()();
  IntColumn get singleton => integer()
      .withDefault(const Constant(1))
      .unique()
      .check(singleton.equals(1))();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get currency => text().withDefault(const Constant('MZN'))();
  TextColumn get rounding => text().withDefault(const Constant('cent'))();
  BoolColumn get commercial => boolean().withDefault(const Constant(true))();
  BoolColumn get poultry => boolean().withDefault(const Constant(false))();
  BoolColumn get finance => boolean().withDefault(const Constant(true))();
  IntColumn get autoLockMinutes => integer().withDefault(const Constant(5))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class Establishments extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get location => text().withDefault(const Constant(''))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Account')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get username => text().unique()();
  TextColumn get role =>
      text().check(role.isIn(['ADMIN', 'MANAGER', 'SELLER']))();
  TextColumn get passwordHash => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  IntColumn get failedAttempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get lockedUntil => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class AccountPermissions extends Table {
  TextColumn get accountId => text().references(Accounts, #id)();
  TextColumn get permission => text()();
  @override
  Set<Column> get primaryKey => {accountId, permission};
}

class Devices extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  TextColumn get userId => text().nullable().references(Accounts, #id)();
  TextColumn get deviceId => text().references(Devices, #id)();
  TextColumn get action => text()();
  TextColumn get entityId => text()();
  TextColumn get details => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class ProductCategories extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get nameKey => text()();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
    {businessId, nameKey},
  ];
}

class Products extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().references(Businesses, #id)();
  TextColumn get categoryId =>
      text().nullable().references(ProductCategories, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get code => text().nullable()();
  TextColumn get barcode => text().nullable()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get unit => text().check(
    unit.isIn(['unit', 'kg', 'g', 'l', 'ml', 'box', 'bag', 'pack', 'dozen']),
  )();
  IntColumn get costMinor =>
      integer().check(costMinor.isBetweenValues(0, 9000000000000))();
  IntColumn get priceMinor =>
      integer().check(priceMinor.isBetweenValues(0, 9000000000000))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
    {businessId, code},
    {businessId, barcode},
  ];
}

class ProductPriceChanges extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get userId => text().references(Accounts, #id)();
  IntColumn get revision => integer()();
  IntColumn get oldCostMinor => integer().nullable()();
  IntColumn get oldPriceMinor => integer().nullable()();
  IntColumn get costMinor => integer()();
  IntColumn get priceMinor => integer()();
  TextColumn get reason => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
    {productId, revision},
  ];
}

@DriftDatabase(
  tables: [
    Businesses,
    Establishments,
    Accounts,
    AccountPermissions,
    Devices,
    AuditLogs,
    ProductCategories,
    Products,
    ProductPriceChanges,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => transaction(() async {
      await m.createAll();
      for (final sql in operationsSchema) {
        await customStatement(sql);
      }
      await _createProductGuards();
      await customStatement(
        'CREATE INDEX audit_business_date ON audit_logs (business_id, created_at)',
      );
      await customStatement(
        'CREATE INDEX establishments_business ON establishments (business_id)',
      );
      await customStatement(
        "CREATE TRIGGER audit_no_update BEFORE UPDATE ON audit_logs BEGIN SELECT RAISE(ABORT, 'Auditoria imutável'); END",
      );
      await customStatement(
        "CREATE TRIGGER audit_no_delete BEFORE DELETE ON audit_logs BEGIN SELECT RAISE(ABORT, 'Auditoria imutável'); END",
      );
      // Drift writes the version after this callback; include it in our commit
      // so an interruption cannot leave new tables with the previous version.
      await customStatement('PRAGMA user_version = $schemaVersion');
    }),
    onUpgrade: (m, from, to) => transaction(() async {
      if (from < 2) {
        await m.createTable(productCategories);
        await m.createTable(products);
        await m.createTable(productPriceChanges);
        await _createProductGuards();
      }
      if (from < 3) {
        for (final sql in operationsSchema) {
          await customStatement(sql);
        }
      }
      await customStatement('PRAGMA user_version = $to');
    }),
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );
  Future<void> _createProductGuards() async {
    await customStatement(
      'CREATE INDEX products_business_name ON products (business_id, name)',
    );
    await customStatement(
      "CREATE TRIGGER price_history_no_update BEFORE UPDATE ON product_price_changes BEGIN SELECT RAISE(ABORT, 'Histórico imutável'); END",
    );
    await customStatement(
      "CREATE TRIGGER price_history_no_delete BEFORE DELETE ON product_price_changes BEGIN SELECT RAISE(ABORT, 'Histórico imutável'); END",
    );
  }
}
