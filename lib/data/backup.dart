import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

class WrongPassword implements Exception {}

const _rounds = 210000;
const _magic = 'walletwise-backup';

/// A backup is readable only with its password: AES-256-GCM, with the key
/// stretched from the password by PBKDF2.
Future<Uint8List> sealBackup(
  Map<String, Object?> data,
  String password, {
  int rounds = _rounds,
}) => compute(_seal, (jsonEncode(data), password, rounds));

Future<Map<String, Object?>> openBackup(
  Uint8List bytes,
  String password,
) async =>
    jsonDecode(await compute(_open, (bytes, password))) as Map<String, Object?>;

Future<SecretKey> _key(String password, List<int> salt, int rounds) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: rounds,
  bits: 256,
).deriveKeyFromPassword(password: password, nonce: salt);

Future<Uint8List> _seal((String, String, int) input) async {
  final (text, password, rounds) = input;
  final salt = SecretKeyData.random(length: 16).bytes;
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode(text),
    secretKey: await _key(password, salt, rounds),
  );
  return utf8.encode(
    jsonEncode({
      'type': _magic,
      'rounds': rounds,
      'salt': base64Encode(salt),
      'data': base64Encode(box.concatenation()),
    }),
  );
}

Future<String> _open((Uint8List, String) input) async {
  final (bytes, password) = input;
  final Map<String, Object?> file;
  try {
    file = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  } catch (_) {
    throw const FormatException('Not a Wallet Wise backup');
  }
  final rounds = file['rounds'];
  if (file['type'] != _magic ||
      rounds is! int ||
      rounds < 1 ||
      rounds > 5000000) {
    throw const FormatException('Not a Wallet Wise backup');
  }
  final cipher = AesGcm.with256bits();
  final box = SecretBox.fromConcatenation(
    base64Decode(file['data'] as String),
    nonceLength: cipher.nonceLength,
    macLength: cipher.macAlgorithm.macLength,
  );
  try {
    return utf8.decode(
      await cipher.decrypt(
        box,
        secretKey: await _key(
          password,
          base64Decode(file['salt'] as String),
          rounds,
        ),
      ),
    );
  } on SecretBoxAuthenticationError {
    throw WrongPassword();
  }
}
