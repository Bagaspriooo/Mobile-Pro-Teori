import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;

  Future<void> initNotification() async {
    if (_isInitialized) return;
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _notificationsPlugin.initialize(initSettings);

    // Minta izin notifikasi untuk Android 13+
    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();

    _isInitialized = true;
  }

  // Notifikasi langsung saat reservasi berhasil
  Future<void> showBookingConfirmation({
    required int id,
    required String serviceName,
    required String stylistName,
    required String timeSlot,
  }) async {
    try {
      await initNotification();

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'booking_confirm_channel',
            'Konfirmasi Booking Salon',
            channelDescription:
                'Notifikasi konfirmasi reservasi salon berhasil',
            importance: Importance.max,
            priority: Priority.high,
          );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
      );

      await _notificationsPlugin.show(
        id,
        'Reservasi Dikonfirmasi!',
        '$serviceName dengan $stylistName pukul $timeSlot WIB berhasil disimpan.',
        platformDetails,
      );
    } catch (e) {
      debugPrint("Error saat menampilkan notifikasi konfirmasi: $e");
    }
  }

  // Notifikasi pengingat terjadwal (1 jam sebelum jadwal)
  Future<void> scheduleBookingReminder({
    required int id,
    required String serviceName,
    required DateTime bookingTime,
  }) async {
    try {
      await initNotification();

      final reminderTime = bookingTime.subtract(const Duration(hours: 1));
      if (reminderTime.isBefore(DateTime.now())) {
        debugPrint("Waktu pengingat sudah terlewat, tidak dijadwalkan.");
        return;
      }

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'booking_reminder_channel',
            'Pengingat Booking Salon',
            channelDescription:
                'Notifikasi pengingat sebelum jadwal booking salon dimulai',
            importance: Importance.max,
            priority: Priority.high,
          );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
      );

      await _notificationsPlugin.zonedSchedule(
        id + 10000,
        'Pengingat Jadwal Salon!',
        'Jadwal perawatan $serviceName Anda tinggal 1 jam lagi.',
        tz.TZDateTime.from(reminderTime, tz.local),
        platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );

      debugPrint("Notifikasi pengingat dijadwalkan untuk ID: ${id + 10000}");
    } catch (e) {
      debugPrint("Error saat menjadwalkan notifikasi: $e");
    }
  }

  Future<void> cancelNotification(int id) async {
    try {
      await _notificationsPlugin.cancel(id);
      await _notificationsPlugin.cancel(id + 10000);
      debugPrint("Notifikasi ID $id berhasil dibatalkan.");
    } catch (e) {
      debugPrint("Error saat membatalkan notifikasi: $e");
    }
  }
}
