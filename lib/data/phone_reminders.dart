import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminders.dart';
import 'store.dart';

/// Hands the reminders to Android, which shows them even when the app is
/// closed. Nothing leaves the phone.
class PhoneReminders {
  PhoneReminders(this._store) {
    _store.addListener(_update);
    _update();
  }

  final MoneyStore _store;
  bool _working = false, _again = false;

  static final _android = AndroidFlutterLocalNotificationsPlugin();
  static Future<void>? _ready;

  static Future<void> _prepare() => _ready ??= _android.initialize(
    settings: const AndroidInitializationSettings('ic_stat_wallet'),
  );

  /// Asks Android's own question if it hasn't been answered yet.
  static Future<bool> allow() async {
    if (kIsWeb) return false;
    try {
      await _prepare();
      return await _android.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> allowed() async {
    if (kIsWeb) return false;
    try {
      return await _android.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// One round at a time. A change during one starts another after it.
  Future<void> _update() async {
    if (_working) {
      _again = true;
      return;
    }
    _working = true;
    try {
      do {
        _again = false;
        await _set();
      } while (_again);
    } catch (e) {
      // The app is fully usable without reminders.
      debugPrint('Reminders: $e');
    } finally {
      _working = false;
    }
  }

  Future<void> _set() async {
    // Later, so that this never runs in the middle of a change.
    await Future<void>.delayed(Duration.zero);
    final now = DateTime.now();
    final alerts = newBudgetAlerts(_store, now);
    final on = reminderChoice(_store)?.on ?? false;
    if (!on && _ready == null) {
      // Clears what was set before reminders were switched off.
      if (_store.setting('reminders') == null) return;
    }
    await _prepare();
    await _android.cancelAllPendingNotifications();
    if (!on) return;
    for (final (i, r) in remindersFor(_store, now).indexed) {
      await _android.zonedSchedule(
        id: i,
        title: r.title,
        body: r.body,
        // The moment itself, so no list of the world's time zones is needed.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: _details,
        scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    for (final (i, r) in alerts.indexed) {
      await _android.show(
        id: 1000 + i,
        title: r.title,
        body: r.body,
        notificationDetails: _details,
      );
    }
  }

  static const _details = AndroidNotificationDetails(
    'reminders',
    'Reminders',
    channelDescription: 'Payments that are due and budgets that run low',
    // Hides the text on a locked screen if the person set the phone to do so.
    visibility: NotificationVisibility.private,
    category: AndroidNotificationCategory.reminder,
  );
}
