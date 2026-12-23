import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup.dart';
import 'store.dart';

enum GoogleProblem implements Exception {
  /// The person closed Google's window, or took the permission away.
  notAllowed,
  offline,

  /// Google refused: no Play services, or the app isn't registered there.
  unavailable,
}

class GoogleFile {
  const GoogleFile(this.id, this.created);

  final String id;
  final DateTime created;
}

/// Asks Google Play services for a pass to the app's own Drive folder. Shows
/// Google's window only when [ask] is set.
typedef GooglePass = Future<String> Function({required bool ask});

const _channel = MethodChannel('walletwise/google');

Future<String> _passFromPhone({required bool ask}) async {
  try {
    return await _channel.invokeMethod<String>('pass', ask) ??
        (throw GoogleProblem.notAllowed);
  } on PlatformException catch (e) {
    throw switch (e.code) {
      'not_allowed' => GoogleProblem.notAllowed,
      'offline' => GoogleProblem.offline,
      _ => GoogleProblem.unavailable,
    };
  }
}

/// Keeps encrypted backups in the app's hidden folder in the person's own
/// Google Drive. The app can't see anything else there. Nothing here runs, and
/// the app never goes online, until the person turns it on or restores.
class GoogleBackup {
  GoogleBackup(
    this.store, {
    this._pass = _passFromPhone,
    this._forgetPass = _forget,
    this._secrets = const FlutterSecureStorage(
      aOptions: AndroidOptions(resetOnError: false),
    ),
    Uri? server,
    DateTime Function()? clock,
    this.rounds,
  }) : _server = server ?? Uri.https('www.googleapis.com'),
       _clock = clock ?? DateTime.now;

  final MoneyStore store;
  final GooglePass _pass;
  final Future<void> Function(String pass) _forgetPass;
  final FlutterSecureStorage _secrets;
  final Uri _server;
  final DateTime Function() _clock;

  /// Fewer make tests quick.
  final int? rounds;

  static const _passwordName = 'google_backup_password';

  /// One a day, so a mistake noticed within the week can still be undone.
  static const keep = 7;

  static Future<void> _forget(String pass) =>
      _channel.invokeMethod('forget', pass);

  bool _running = false;

  /// Google's own window first, so a refusal changes nothing.
  Future<void> connect() => _pass(ask: true);

  Future<void> turnOn(String password) async {
    await _secrets.write(key: _passwordName, value: password);
    await backUp();
    store.googleBackupOn = true;
  }

  Future<void> turnOff() async {
    store.googleBackupOn = false;
    await _secrets.delete(key: _passwordName);
  }

  Future<void> backUp() async {
    final password = await _secrets.read(key: _passwordName);
    if (password == null) throw GoogleProblem.notAllowed;
    final data = store.export();
    final bytes = rounds == null
        ? await sealBackup(data, password)
        : await sealBackup(data, password, rounds: rounds!);
    await _upload(bytes);
    store.lastGoogleBackup = _clock();
    // The new one is safe by now, so failing to tidy up doesn't matter.
    try {
      for (final old in (await list()).skip(keep)) {
        await _send('DELETE', '/drive/v3/files/${old.id}');
      }
    } on GoogleProblem catch (_) {}
  }

  /// Once a day, when the app is opened. Stays quiet if it can't: Settings
  /// shows when the last one was made.
  Future<void> backUpIfDue() async {
    final last = store.lastGoogleBackup;
    final now = _clock();
    if (_running || !store.googleBackupOn || store.accounts.isEmpty) return;
    if (last != null && _day(last) == _day(now)) return;
    _running = true;
    try {
      await backUp();
    } on Exception catch (_) {
    } finally {
      _running = false;
    }
  }

  static (int, int, int) _day(DateTime d) => (d.year, d.month, d.day);

  /// Newest first.
  Future<List<GoogleFile>> list() async {
    final body = await _send(
      'GET',
      '/drive/v3/files',
      query: {
        'spaces': 'appDataFolder',
        'orderBy': 'createdTime desc',
        'pageSize': '100',
        'fields': 'files(id,createdTime)',
      },
    );
    final files = (jsonDecode(utf8.decode(body)) as Map)['files'] as List;
    return [
      for (final f in files.cast<Map<String, Object?>>())
        GoogleFile(
          f['id'] as String,
          DateTime.parse(f['createdTime'] as String).toLocal(),
        ),
    ];
  }

  Future<void> restore(GoogleFile file, String password) async {
    final bytes = await _send(
      'GET',
      '/drive/v3/files/${file.id}',
      query: {'alt': 'media'},
    );
    store
      ..import(await openBackup(bytes, password))
      ..setSetting('onboarded', '1');
  }

  Future<void> deleteAll() async {
    await turnOff();
    for (var files = await list(); files.isNotEmpty; files = await list()) {
      for (final f in files) {
        await _send('DELETE', '/drive/v3/files/${f.id}');
      }
    }
    store.lastGoogleBackup = null;
  }

  Future<void> _upload(Uint8List bytes) async {
    const edge = 'wallet-wise-edge';
    final about = jsonEncode({
      'name': 'wallet-wise.wwbackup',
      'parents': ['appDataFolder'],
    });
    await _send(
      'POST',
      '/upload/drive/v3/files',
      query: {'uploadType': 'multipart', 'fields': 'id'},
      type: 'multipart/related; boundary=$edge',
      body: [
        ...utf8.encode(
          '--$edge\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
          '$about\r\n--$edge\r\nContent-Type: application/octet-stream\r\n\r\n',
        ),
        ...bytes,
        ...utf8.encode('\r\n--$edge--\r\n'),
      ],
    );
  }

  Future<Uint8List> _send(
    String method,
    String path, {
    Map<String, String>? query,
    String? type,
    List<int>? body,
    bool again = false,
  }) async {
    final pass = await _pass(ask: false);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    final int status;
    final Uint8List answer;
    try {
      final request = await client.openUrl(
        method,
        _server.replace(path: path, queryParameters: query),
      );
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $pass');
      if (body != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, type!);
        request
          ..contentLength = body.length
          ..add(body);
      }
      final response = await request.close().timeout(
        const Duration(minutes: 1),
      );
      status = response.statusCode;
      final all = BytesBuilder(copy: false);
      await response.timeout(const Duration(minutes: 1)).forEach(all.add);
      answer = all.takeBytes();
    } on IOException {
      throw GoogleProblem.offline;
    } on TimeoutException {
      throw GoogleProblem.offline;
    } finally {
      client.close(force: true);
    }
    if (status >= 200 && status < 300) return answer;
    // Gone already is as good as deleted.
    if (method == 'DELETE' && status == 404) return answer;
    if (status == 401) {
      await _forgetPass(pass);
      if (!again) {
        return _send(
          method,
          path,
          query: query,
          type: type,
          body: body,
          again: true,
        );
      }
      throw GoogleProblem.notAllowed;
    }
    throw GoogleProblem.unavailable;
  }
}
