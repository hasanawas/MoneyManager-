import 'package:sqlite3/sqlite3.dart';

import 'database.dart';

MoneyDatabase openMoneyFile(String path, {required String key}) =>
    MoneyDatabase.over(sqlite3.open(path), key: key);

MoneyDatabase openMoneyInMemory() => MoneyDatabase.over(sqlite3.openInMemory());
