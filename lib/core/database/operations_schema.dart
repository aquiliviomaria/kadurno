/// Additive schema v3. Quantities are thousandths; money is integer cents.
final operationsSchema = <String>[
  '''CREATE TABLE business_records (
    id TEXT PRIMARY KEY, business_id TEXT NOT NULL REFERENCES businesses(id),
    store_id TEXT REFERENCES establishments(id), kind TEXT NOT NULL,
    data TEXT NOT NULL CHECK(json_valid(data)), revision INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    user_id TEXT NOT NULL REFERENCES accounts(id))''',
  'CREATE INDEX records_kind_store ON business_records(kind, store_id, created_at)',
  '''CREATE TABLE stock_balances (
    store_id TEXT NOT NULL REFERENCES establishments(id),
    product_id TEXT NOT NULL REFERENCES products(id),
    quantity INTEGER NOT NULL CHECK(quantity >= 0 AND quantity <= 9000000000000),
    value_minor INTEGER NOT NULL CHECK(value_minor >= 0 AND value_minor <= 9000000000000),
    PRIMARY KEY(store_id, product_id))''',
  '''CREATE TABLE stock_batches (
    id TEXT PRIMARY KEY, store_id TEXT NOT NULL REFERENCES establishments(id),
    product_id TEXT NOT NULL REFERENCES products(id),
    remaining INTEGER NOT NULL CHECK(remaining >= 0),
    expires TEXT, label TEXT NOT NULL, created_at INTEGER NOT NULL)''',
  'CREATE INDEX batches_fefo ON stock_batches(store_id, product_id, expires, created_at)',
  '''CREATE TABLE stock_movements (
    id TEXT PRIMARY KEY, store_id TEXT NOT NULL REFERENCES establishments(id),
    product_id TEXT NOT NULL REFERENCES products(id),
    record_id TEXT NOT NULL REFERENCES business_records(id),
    user_id TEXT NOT NULL REFERENCES accounts(id), kind TEXT NOT NULL,
    quantity INTEGER NOT NULL, value_minor INTEGER NOT NULL,
    created_at INTEGER NOT NULL)''',
  '''CREATE TABLE business_ledger (
    id TEXT PRIMARY KEY, store_id TEXT NOT NULL REFERENCES establishments(id),
    record_id TEXT NOT NULL REFERENCES business_records(id),
    user_id TEXT NOT NULL REFERENCES accounts(id), kind TEXT NOT NULL,
    method TEXT NOT NULL, cash_minor INTEGER NOT NULL DEFAULT 0,
    revenue_minor INTEGER NOT NULL DEFAULT 0, cogs_minor INTEGER NOT NULL DEFAULT 0,
    expense_minor INTEGER NOT NULL DEFAULT 0,
    session_id TEXT REFERENCES business_records(id), created_at INTEGER NOT NULL)''',
  'CREATE INDEX ledger_period ON business_ledger(store_id, created_at)',
  for (final table in ['stock_movements', 'business_ledger']) ...[
    "CREATE TRIGGER ${table}_immutable_update BEFORE UPDATE ON $table BEGIN SELECT RAISE(ABORT, 'Movimento imutável'); END",
    "CREATE TRIGGER ${table}_immutable_delete BEFORE DELETE ON $table BEGIN SELECT RAISE(ABORT, 'Movimento imutável'); END",
  ],
];

const backupTables = [
  'businesses',
  'establishments',
  'accounts',
  'account_permissions',
  'devices',
  'audit_logs',
  'product_categories',
  'products',
  'product_price_changes',
  'business_records',
  'stock_balances',
  'stock_batches',
  'stock_movements',
  'business_ledger',
];
