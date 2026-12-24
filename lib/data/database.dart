import 'package:sqlite3/common.dart';

/// The encrypted file on the phone. Every table's columns match the `toMap` of
/// its model, so rows, backups and models share one shape.
class MoneyDatabase {
  MoneyDatabase._(this._db);

  final CommonDatabase _db;

  static const tables = [
    'accounts',
    'categories',
    'loans',
    'transactions',
    'budgets',
    'recurring',
    'goals',
    'goal_entries',
    'settings',
  ];

  /// Takes over [db], locking it with [key] unless it only lives in memory.
  factory MoneyDatabase.over(CommonDatabase db, {String? key}) {
    try {
      // Only the encrypting build knows this pragma. Without this check, a
      // wrong library would quietly store everything in the clear.
      if (db.select('PRAGMA cipher').isEmpty) {
        throw StateError('This build cannot encrypt the database.');
      }
      if (key != null) {
        assert(RegExp(r'^[0-9a-f]{64}$').hasMatch(key));
        db.execute("PRAGMA key = '$key'");
      }
      // Fails here if the key is wrong.
      final version =
          db.select('PRAGMA user_version').first.values.first as int;
      db.execute('PRAGMA foreign_keys = ON');
      // Saving then waits for the phone's storage far less often. A crash
      // can't damage the file or lose anything saved.
      db.execute('PRAGMA journal_mode = WAL');
      db.execute('PRAGMA synchronous = NORMAL');
      if (version <= _upgrades.length) {
        db.execute('BEGIN');
        if (version == 0) {
          db.execute(_schema);
        } else {
          _upgrades.skip(version - 1).forEach(db.execute);
        }
        db.execute('PRAGMA user_version = ${_upgrades.length + 1}');
        db.execute('COMMIT');
      }
      return MoneyDatabase._(db);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  /// What turns a file of each older version into the next one, from version 1.
  static const _upgrades = [
    // What a transaction was before the currency changed.
    '''
ALTER TABLE transactions ADD COLUMN original_amount INTEGER;
ALTER TABLE transactions ADD COLUMN original_currency TEXT;
''',
    'ALTER TABLE categories ADD COLUMN color TEXT;',
    'ALTER TABLE categories ADD COLUMN parent_id TEXT '
        'REFERENCES categories(id) DEFERRABLE INITIALLY DEFERRED;',
    '''
$_loansAndGoals
ALTER TABLE transactions ADD COLUMN loan_id TEXT REFERENCES loans(id);
''',
  ];

  static const _loansAndGoals = '''
CREATE TABLE loans (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, lent INTEGER NOT NULL,
  opening INTEGER NOT NULL, due TEXT, note TEXT NOT NULL,
  settled INTEGER NOT NULL, created_at INTEGER NOT NULL
) STRICT;
CREATE TABLE goals (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, target INTEGER NOT NULL, due TEXT,
  created_at INTEGER NOT NULL
) STRICT;
CREATE TABLE goal_entries (
  id TEXT PRIMARY KEY, goal_id TEXT NOT NULL REFERENCES goals(id),
  amount INTEGER NOT NULL, date TEXT NOT NULL, created_at INTEGER NOT NULL
) STRICT;
''';

  static const _schema =
      '''
$_loansAndGoals
CREATE TABLE accounts (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
  custom_type TEXT NOT NULL, last4 TEXT NOT NULL, opening_balance INTEGER NOT NULL,
  credit_limit INTEGER, statement_day INTEGER, due_day INTEGER,
  linked_account_id TEXT REFERENCES accounts(id) DEFERRABLE INITIALLY DEFERRED,
  style INTEGER NOT NULL, archived INTEGER NOT NULL
) STRICT;
CREATE TABLE categories (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, income INTEGER NOT NULL,
  icon TEXT NOT NULL, color TEXT,
  parent_id TEXT REFERENCES categories(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE transactions (
  id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  account_id TEXT NOT NULL REFERENCES accounts(id),
  to_account_id TEXT REFERENCES accounts(id),
  card_id TEXT REFERENCES accounts(id),
  category_id TEXT REFERENCES categories(id),
  date TEXT NOT NULL, payee TEXT NOT NULL, note TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  original_amount INTEGER, original_currency TEXT,
  loan_id TEXT REFERENCES loans(id)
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
''';

  List<Map<String, Object?>> all(String table) => [
    for (final row in _db.select('SELECT * FROM $table')) {...row},
  ];

  void put(String table, Map<String, Object?> row) {
    assert(tables.contains(table));
    final columns = row.keys.toList();
    final updates = columns
        .where((c) => c != 'id')
        .map((c) => '$c = excluded.$c');
    _db.execute(
      'INSERT INTO $table (${columns.join(', ')}) '
      'VALUES (${columns.map((_) => '?').join(', ')}) '
      'ON CONFLICT(id) DO UPDATE SET ${updates.join(', ')}',
      row.values.toList(),
    );
  }

  void remove(String table, String id) {
    assert(tables.contains(table));
    _db.execute('DELETE FROM $table WHERE id = ?', [id]);
  }

  /// All of [work] is saved, or none of it.
  void atomically(void Function() work) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      work();
      _db.execute('COMMIT');
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void clear() {
    for (final table in tables.reversed) {
      _db.execute('DELETE FROM $table');
    }
  }

  void close() => _db.close();
}
