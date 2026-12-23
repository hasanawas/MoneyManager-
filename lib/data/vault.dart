import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'native_database.dart';
import 'store.dart';

/// The data file exists but its key is gone or wrong, for example after the
/// phone's secure storage was reset.
class UnreadableData implements Exception {}

/// Opens the data file with a random key that only this phone's secure storage
/// holds.
class Vault {
  // resetOnError would silently delete the key, and with it all the data.
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _keyName = 'database_key';

  static Future<File> _file() async =>
      File(p.join((await getApplicationSupportDirectory()).path, 'money.db'));

  static Future<MoneyDatabase> open() async {
    final file = await _file();
    var key = await _storage.read(key: _keyName);
    if (key == null) {
      if (await file.exists()) throw UnreadableData();
      key = newId() + newId();
      await _storage.write(key: _keyName, value: key);
      if (await _storage.read(key: _keyName) != key) {
        throw StateError('Secure storage did not keep the key');
      }
    }
    return openMoneyFile(file.path, key: key);
  }

  /// Keeps the unreadable file beside the new one rather than deleting it.
  static Future<void> setAside() async {
    final file = await _file();
    final mark = '.unreadable-${DateTime.now().millisecondsSinceEpoch}';
    // The newest changes may still be in the files SQLite keeps beside it.
    for (final part in ['', '-wal', '-shm']) {
      final f = File('${file.path}$part');
      if (await f.exists()) await f.rename('${file.path}$mark$part');
    }
    await _storage.delete(key: _keyName);
  }
}
