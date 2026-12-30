import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/product_model.dart';
import '../models/user_preferences.dart';
import '../utils/app_logger.dart';

/// Fully local warranty reminders (no push/FCM, no network).
///
/// Reminders are scheduled as absolute instants on the device and are rebuilt
/// from local data whenever products/warranties or preferences change.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channelId = 'warranty_alerts';
  static const _channelName = 'Warranty Alerts';
  static const _channelDesc = 'Notifications for warranty expiry reminders';
  static const _askedKey = 'notification_permission_requested';
  static const _ledgerKey = 'notification_reminder_ledger';
  static const _reminderHour = 9;
  static const _weeklyLookahead = 8;
  static const _maxScheduled = 60; // Android/iOS cap pending notifications

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// Called with a product id when the user taps a notification.
  void Function(String productId)? onProductTap;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tzdata.initializeTimeZones();
      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (details) {
          final payload = details.payload;
          if (payload != null && payload.startsWith('productId:')) {
            onProductTap?.call(payload.substring('productId:'.length));
          }
        },
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              _channelId,
              _channelName,
              description: _channelDesc,
              importance: Importance.high,
            ),
          );
      _initialized = true;
    } catch (e, st) {
      AppLogger.error('[Notifications] init failed', error: e, stackTrace: st);
    }
  }

  Future<bool> isPermissionGranted() async {
    try {
      if (Platform.isAndroid) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.areNotificationsEnabled() ??
            false;
      }
      if (Platform.isIOS) {
        final p = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return p?.isEnabled ?? false;
      }
    } catch (e) {
      AppLogger.error('[Notifications] permission check failed', error: e);
    }
    return false;
  }

  /// Whether [requestPermission] has ever been called on this install.
  Future<bool> hasRequestedPermission() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_askedKey) ?? false;
  }

  /// True when the user was already asked and the permission is still off,
  /// so the OS will not prompt again.
  Future<bool> isPermissionDenied() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_askedKey) ?? false)) return false;
    return !await isPermissionGranted();
  }

  Future<bool> requestPermission() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_askedKey, true);
    try {
      if (Platform.isAndroid) {
        final granted =
            await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
        // Fire-and-forget: these each show a single native system dialog
        // (no manual settings navigation) so reminders keep firing on
        // OEMs (e.g. Samsung) that otherwise throttle background alarms.
        await _requestExactAlarmAndBatteryExemption();
        return granted;
      }
      if (Platform.isIOS) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      }
    } catch (e) {
      AppLogger.error('[Notifications] permission request failed', error: e);
    }
    return false;
  }

  /// Requests exact-alarm scheduling and battery-optimization exemption.
  /// Both show a single native confirmation dialog; neither requires the
  /// user to open device Settings manually.
  Future<void> _requestExactAlarmAndBatteryExemption() async {
    try {
      if (await ph.Permission.scheduleExactAlarm.isDenied) {
        await ph.Permission.scheduleExactAlarm.request();
      }
    } catch (e) {
      AppLogger.error('[Notifications] exact alarm request failed', error: e);
    }
    try {
      if (await ph.Permission.ignoreBatteryOptimizations.isDenied) {
        await ph.Permission.ignoreBatteryOptimizations.request();
      }
    } catch (e) {
      AppLogger.error(
        '[Notifications] battery optimization request failed',
        error: e,
      );
    }
  }

  Future<bool> _canUseExactAlarms() async {
    if (!Platform.isAndroid) return false;
    try {
      return await ph.Permission.scheduleExactAlarm.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Removes every scheduled and shown reminder (e.g. on sign-out).
  Future<void> cancelAll() async {
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      AppLogger.error('[Notifications] cancelAll failed', error: e);
    }
  }

  /// Rebuild all scheduled reminders from the given local data.
  Future<void> rescheduleAll(
    List<Product> products,
    UserPreferences prefs,
  ) async {
    if (!_initialized) await initialize();
    if (!_initialized) return;
    try {
      if (!await isPermissionGranted()) {
        await _plugin.cancelAll();
        return;
      }

      final pending = await _plugin.pendingNotificationRequests();
      final now = DateTime.now();
      final entries = <_Reminder>[];

      for (final product in products) {
        for (final w in product.warranties) {
          if (!w.isActive) continue;
          final end = DateTime(w.endDate.year, w.endDate.month, w.endDate.day);
          if (prefs.warrantyExpirationReminders) {
            entries.add(
              _Reminder(
                end.subtract(const Duration(days: 30)),
                'Warranty expiring soon',
                '${product.name} warranty expires in 30 days.',
                product.id,
              ),
            );
            entries.add(
              _Reminder(
                end.subtract(const Duration(days: 7)),
                'Warranty expiring soon',
                '${product.name} warranty expires in 7 days.',
                product.id,
              ),
            );
          }
          if (prefs.criticalWarrantyAlerts) {
            // "3 days or less remaining": one alert per day from 3 days out.
            for (var days = 3; days >= 0; days--) {
              entries.add(
                _Reminder(
                  end.subtract(Duration(days: days)),
                  switch (days) {
                    0 => 'Warranty expires today',
                    1 => 'Warranty expires tomorrow',
                    _ => 'Warranty expiring soon',
                  },
                  switch (days) {
                    0 => '${product.name} warranty expires today.',
                    1 => '${product.name} warranty expires tomorrow.',
                    _ => '${product.name} warranty expires in $days days.',
                  },
                  product.id,
                ),
              );
            }
          }
        }
      }

      // Catch up on today's reminders whose time has passed but that the user
      // never received: either still pending (delayed by inexact alarms,
      // Doze, OEM throttling — cancelAll below would drop them) or never
      // scheduled on this device (e.g. added after the reminder hour, or
      // scheduled by an older build that couldn't deliver them). The ledger
      // records reminders already handed to the OS so they aren't repeated.
      final today = DateTime(now.year, now.month, now.day);
      final storage = await SharedPreferences.getInstance();
      final ledger = (storage.getStringList(_ledgerKey) ?? const <String>[])
          .where((k) => !_Reminder.dayOfKey(k).isBefore(today))
          .toSet();
      final pendingKeys = pending.map((p) => '${p.title}|${p.body}').toSet();
      final overdueToday = entries.where(
        (e) =>
            e.day == today &&
            !e.at(_reminderHour).isAfter(now) &&
            (!ledger.contains(e.key) ||
                pendingKeys.contains('${e.title}|${e.body}')),
      );

      await _plugin.cancelAll();

      var overdueId = 200000;
      for (final r in overdueToday) {
        await _plugin.show(
          overdueId++,
          r.title,
          r.body,
          _details,
          payload: 'productId:${r.productId}',
        );
        ledger.add(r.key);
      }

      final scheduled =
          entries.where((e) => e.at(_reminderHour).isAfter(now)).toList()
            ..sort((a, b) => a.day.compareTo(b.day));

      final exact = await _canUseExactAlarms();
      var id = 1;
      for (final r in scheduled.take(_maxScheduled - _weeklyLookahead)) {
        ledger.add(r.key);
        await _schedule(
          id++,
          r.at(_reminderHour),
          r.title,
          r.body,
          r.productId,
          exact,
        );
      }
      await storage.setStringList(_ledgerKey, ledger.toList());

      if (prefs.weeklySummary) {
        final expiring = products.where((p) => p.hasExpiringWarranty).length;
        var next = DateTime(now.year, now.month, now.day, _reminderHour);
        while (next.weekday != DateTime.monday || !next.isAfter(now)) {
          next = next.add(const Duration(days: 1));
        }
        for (var i = 0; i < _weeklyLookahead; i++) {
          await _schedule(
            100000 + i,
            next.add(Duration(days: 7 * i)),
            'Weekly warranty summary',
            '${products.length} products tracked, $expiring expiring soon.',
            null,
            exact,
          );
        }
      }
    } catch (e, st) {
      AppLogger.error(
        '[Notifications] reschedule failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _schedule(
    int id,
    DateTime when,
    String title,
    String body,
    String? productId,
    bool useExactAlarm,
  ) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      // Absolute instant; independent of the tz database's local zone.
      tz.TZDateTime.from(when, tz.UTC),
      _details,
      // Exact mode fires precisely on time, even in Doze; falls back to
      // inexact (best-effort, may be delayed) when the exact-alarm
      // permission hasn't been granted.
      androidScheduleMode: useExactAlarm
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: productId == null ? null : 'productId:$productId',
    );
  }
}

class _Reminder {
  final DateTime day;
  final String title;
  final String body;
  final String productId;
  _Reminder(this.day, this.title, this.body, this.productId);

  DateTime at(int hour) => DateTime(day.year, day.month, day.day, hour);

  String get key =>
      '${day.year}-${day.month}-${day.day}|$productId|$title|$body';

  static DateTime dayOfKey(String key) {
    final p = key.split('|').first.split('-').map(int.tryParse).toList();
    if (p.length != 3 || p.contains(null)) return DateTime(0);
    return DateTime(p[0]!, p[1]!, p[2]!);
  }
}
