import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'database.dart';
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
    return MoneyDatabase.open(file.path, key: key);
  }

  /// Keeps the unreadable file beside the new one rather than deleting it.
  static Future<void> setAside() async {
    final file = await _file();
    if (await file.exists()) {
      await file.rename(
        '${file.path}.unreadable-${DateTime.now().millisecondsSinceEpoch}',
      );
    }
    await _storage.delete(key: _keyName);
  }
}

enum UnlockResult { unlocked, refused, noScreenLock }

class PhoneLock {
  static final _auth = LocalAuthentication();
  static const _channel = MethodChannel('walletwise/privacy');

  static Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  /// Fingerprint or face, or the phone's own PIN, pattern or password.
  static Future<UnlockResult> ask(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason)
          ? UnlockResult.unlocked
          : UnlockResult.refused;
    } on LocalAuthException catch (e) {
      return e.code == LocalAuthExceptionCode.noCredentialsSet
          ? UnlockResult.noScreenLock
          : UnlockResult.refused;
    }
  }

  /// Blanks the app in the recent-apps view and blocks screenshots.
  static Future<void> hideFromRecents(bool hide) async {
    try {
      await _channel.invokeMethod<void>('setSecure', hide);
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
