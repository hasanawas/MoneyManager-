import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_wise/data/backup.dart';
import 'package:wallet_wise/data/google_backup.dart';
import 'package:wallet_wise/data/store.dart';

import 'helpers.dart';

/// Answers like Google Drive's app folder.
class FakeDrive {
  FakeDrive(this._server) {
    _server.listen(_answer);
  }

  final HttpServer _server;
  final files = <String, List<int>>{};
  final created = <String, DateTime>{};
  final requests = <String>[];
  String goodPass = 'pass-1';
  int? refuseWith;
  var _n = 0;

  late final address = Uri.parse('http://localhost:${_server.port}');
  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final body = [for (final part in await request.toList()) ...part];
    requests.add('${request.method} ${request.uri.path}');
    final response = request.response;
    final id = request.uri.pathSegments.last;
    if (request.headers.value('authorization') != 'Bearer $goodPass') {
      response.statusCode = 401;
    } else if (refuseWith != null) {
      response.statusCode = refuseWith!;
    } else if (request.method == 'POST') {
      final edge = request.headers.contentType!.parameters['boundary']!;
      final text = latin1.decode(body);
      expect(text, contains('"parents":["appDataFolder"]'));
      final part = text.split('--$edge')[2];
      final name = 'file${++_n}';
      files[name] = latin1.encode(
        part.substring(part.indexOf('\r\n\r\n') + 4, part.length - 2),
      );
      created[name] = DateTime.utc(2026, 12).add(Duration(hours: _n));
      response.write(jsonEncode({'id': name}));
    } else if (request.method == 'DELETE') {
      if (files.remove(id) == null) response.statusCode = 404;
    } else if (request.uri.queryParameters['alt'] == 'media') {
      response.add(files[id]!);
    } else {
      expect(request.uri.queryParameters['spaces'], 'appDataFolder');
      final ids = files.keys.toList()
        ..sort((a, b) => created[b]!.compareTo(created[a]!));
      response.write(
        jsonEncode({
          'files': [
            for (final id in ids)
              {'id': id, 'createdTime': created[id]!.toIso8601String()},
          ],
        }),
      );
    }
    await response.close();
  }
}

void main() {
  late FakeDrive drive;
  late DateTime now;
  late String pass;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    drive = FakeDrive(await HttpServer.bind('localhost', 0));
    now = DateTime(2026, 12, 23, 9);
    pass = 'pass-1';
  });
  tearDown(() => drive.close());

  GoogleBackup google(MoneyStore store) => GoogleBackup(
    store,
    pass: ({required ask}) async => pass,
    forgetPass: (_) async => pass = 'pass-2',
    server: drive.address,
    clock: () => now,
    rounds: 1000,
  );

  test('backs up encrypted and restores on another phone', () async {
    final old = newStore()..saveAccount(bank);
    await google(old).turnOn('correct horse');
    expect(old.googleBackupOn, isTrue);
    expect(old.lastGoogleBackup, now);
    expect(
      utf8.decode(drive.files.values.single),
      isNot(contains('openingBalance')),
    );

    final fresh = newStore();
    final there = google(fresh);
    final file = (await there.list()).single;
    await expectLater(
      there.restore(file, 'wrong password'),
      throwsA(isA<WrongPassword>()),
    );
    expect(fresh.accounts, isEmpty);
    await there.restore(file, 'correct horse');
    expect(fresh.accounts.single.id, 'bank');
    expect(fresh.onboarded, isTrue);
    // Each phone decides for itself whether to use Google.
    expect(fresh.googleBackupOn, isFalse);
    expect(fresh.lastGoogleBackup, isNull);
  });

  test('backs up once a day, and only when it is on', () async {
    final store = newStore()..saveAccount(bank);
    final g = google(store);
    await g.backUpIfDue();
    expect(drive.requests, isEmpty);

    await g.turnOn('correct horse');
    await g.backUpIfDue();
    expect(drive.files, hasLength(1));
    now = now.add(const Duration(days: 1));
    await Future.wait([g.backUpIfDue(), g.backUpIfDue()]);
    expect(drive.files, hasLength(2));

    await g.turnOff();
    now = now.add(const Duration(days: 1));
    await g.backUpIfDue();
    expect(drive.files, hasLength(2));
  });

  test('an empty app never pushes out real backups by itself', () async {
    final store = newStore();
    final g = google(store);
    await g.turnOn('correct horse');
    now = now.add(const Duration(days: 1));
    await g.backUpIfDue();
    expect(drive.files, hasLength(1));
  });

  test('keeps the newest backups and can delete them all', () async {
    final store = newStore()..saveAccount(bank);
    final g = google(store);
    await g.turnOn('correct horse');
    for (var i = 0; i < GoogleBackup.keep + 1; i++) {
      await g.backUp();
    }
    expect(drive.files, hasLength(GoogleBackup.keep));
    expect(drive.files, isNot(contains('file1')));
    await g.deleteAll();
    expect(drive.files, isEmpty);
    expect(store.googleBackupOn, isFalse);
    expect(store.lastGoogleBackup, isNull);
    expect(store.accounts, hasLength(1));
  });

  test('gets a new pass when the old one has run out', () async {
    drive.goodPass = 'pass-2';
    expect(await google(newStore()).list(), isEmpty);
    drive.goodPass = 'pass-3';
    await expectLater(
      google(newStore()).list(),
      throwsA(GoogleProblem.notAllowed),
    );
  });

  test('stays off when Google refuses or cannot be reached', () async {
    final store = newStore()..saveAccount(bank);
    drive.refuseWith = 403;
    await expectLater(
      google(store).turnOn('correct horse'),
      throwsA(GoogleProblem.unavailable),
    );
    drive.refuseWith = null;
    await drive.close();
    await expectLater(
      google(store).turnOn('correct horse'),
      throwsA(GoogleProblem.offline),
    );
    expect(store.googleBackupOn, isFalse);
    expect(store.lastGoogleBackup, isNull);
    store.googleBackupOn = true;
    await google(store).backUpIfDue();
    expect(store.lastGoogleBackup, isNull);
  });
}
