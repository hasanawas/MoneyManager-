import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

enum UnlockResult { unlocked, refused, noScreenLock }

class PhoneLock {
  static final _auth = LocalAuthentication();
  static const _channel = MethodChannel('walletwise/privacy');

  static Future<bool> available() async {
    if (kIsWeb) return false;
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
