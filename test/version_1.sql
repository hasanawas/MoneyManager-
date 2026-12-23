-- A data file as version 1.0 of the app made it.
CREATE TABLE accounts (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
  custom_type TEXT NOT NULL, last4 TEXT NOT NULL, opening_balance INTEGER NOT NULL,
  credit_limit INTEGER, statement_day INTEGER, due_day INTEGER,
  linked_account_id TEXT REFERENCES accounts(id) DEFERRABLE INITIALLY DEFERRED,
  style INTEGER NOT NULL, archived INTEGER NOT NULL
) STRICT;
CREATE TABLE categories (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, income INTEGER NOT NULL,
  icon TEXT NOT NULL
) STRICT;
CREATE TABLE transactions (
  id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  account_id TEXT NOT NULL REFERENCES accounts(id),
  to_account_id TEXT REFERENCES accounts(id),
  card_id TEXT REFERENCES accounts(id),
  category_id TEXT REFERENCES categories(id),
  date TEXT NOT NULL, payee TEXT NOT NULL, note TEXT NOT NULL,
  created_at INTEGER NOT NULL
) STRICT;
CREATE TABLE budgets (
  id TEXT PRIMARY KEY REFERENCES categories(id), amount INTEGER NOT NULL
) STRICT;
CREATE TABLE recurring (
  id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  account_id TEXT NOT NULL REFERENCES accounts(id),
  to_account_id TEXT REFERENCES accounts(id),
  card_id TEXT REFERENCES accounts(id),
  category_id TEXT REFERENCES categories(id),
  payee TEXT NOT NULL, note TEXT NOT NULL,
  repeat TEXT NOT NULL, start TEXT NOT NULL, done INTEGER NOT NULL,
  paused INTEGER NOT NULL
) STRICT;
CREATE TABLE settings (id TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;
INSERT INTO accounts VALUES ('bank', 'Bank', 'bank', '', '', 100000, NULL, NULL, NULL, NULL, 0, 0);
INSERT INTO categories VALUES ('groceries', 'Groceries', 0, 'cart');
INSERT INTO transactions VALUES ('t', 'expense', 25000, 'bank', NULL, NULL, 'groceries', '2026-12-01', 'Keells', '', 1);
PRAGMA user_version = 1;
