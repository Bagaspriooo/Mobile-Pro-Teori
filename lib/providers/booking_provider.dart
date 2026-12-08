import 'package:flutter/material.dart';
import 'package:booking_salon/models/booking_model.dart';
import 'package:booking_salon/services/api_service.dart';
import 'package:booking_salon/services/google_calendar_service.dart';
import 'package:booking_salon/services/notification_service.dart';

class BookingProvider with ChangeNotifier {
  final List<BookingModel> _bookings = [];
  final Set<String> _slotLocks =
      {}; // Kunci slot deterministik pencegah double booking
  final GoogleCalendarService _calendarService = GoogleCalendarService();
  final NotificationService _notificationService = NotificationService();
  final ApiService _apiService = ApiService();

  String _currentUsername = '';
  String _currentRole = 'Pengguna';
  bool _isLoading = false;

  List<BookingModel> get bookings => List.unmodifiable(_bookings);
  String get currentUsername => _currentUsername;
  String get currentRole => _currentRole;
  bool get isAdmin => _currentRole == 'Admin';
  bool get isLoading => _isLoading;

  // Membuat kunci slot unik: stylist_YYYY-MM-DD_HH:mm
  String _buildSlotLockKey(String stylistName, DateTime date, String timeSlot) {
    final dateKey =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return '${stylistName.trim().toLowerCase()}_${dateKey}_$timeSlot';
  }

  bool isSlotBooked(String stylistName, DateTime date, String timeSlot) {
    final lockKey = _buildSlotLockKey(stylistName, date, timeSlot);
    return _slotLocks.contains(lockKey);
  }

  /// Login ke database untuk mengecek user & role, lalu memuat riwayat booking
  /// Mengembalikan `null` jika berhasil, atau pesan error (String) jika gagal.
  Future<String?> login(String username) async {
    _isLoading = true;
    notifyListeners();

    try {
      final userData = await _apiService.login(username);
      _currentUsername = userData['username'].toString();
      _currentRole = userData['role'].toString();

      await loadBookingsFromDatabase();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void logout() {
    _currentUsername = '';
    _currentRole = 'Pengguna';
    _bookings.clear();
    _slotLocks.clear();
    notifyListeners();
  }

  /// Sinkronisasi daftar reservasi & kunci slot dari MySQL
  Future<void> loadBookingsFromDatabase() async {
    if (_currentUsername.isEmpty) return;

    try {
      final rows = await _apiService.fetchBookings(
        username: _currentUsername,
        role: _currentRole,
      );

      _bookings.clear();
      _slotLocks.clear();

      for (final row in rows) {
        final dateParts = row['booking_date'].toString().split('-');
        final timeParts = row['time_slot'].toString().split(':');

        final scheduledDateTime = DateTime(
          int.parse(dateParts[0]),
          int.parse(dateParts[1]),
          int.parse(dateParts[2]),
          int.parse(timeParts[0]),
          int.parse(timeParts[1]),
        );

        final booking = BookingModel(
          bookingId: row['booking_code'].toString(),
          customerName: row['username']?.toString() ?? 'Pelanggan',
          serviceName: row['service_name'].toString(),
          stylistName: row['stylist_name'].toString(),
          bookingDateTime: scheduledDateTime,
          price: double.tryParse(row['price'].toString()) ?? 0.0,
          status: row['status']?.toString() ?? 'Confirmed',
          googleCalendarEventId: row['google_calendar_event_id']?.toString(),
        );

        _bookings.add(booking);
        _slotLocks.add(
          _buildSlotLockKey(
            booking.stylistName,
            scheduledDateTime,
            row['time_slot'].toString(),
          ),
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint("Error saat loadBookingsFromDatabase: $e");
    }
  }

  /// Mengembalikan `null` jika berhasil, atau pesan error (String) jika gagal / bentrok.
  Future<String?> createBooking({
    required String serviceName,
    required String stylistName,
    required DateTime date,
    required String timeSlot,
    required int durationMinutes,
    required double price,
    required bool syncToCalendar,
  }) async {
    final lockKey = _buildSlotLockKey(stylistName, date, timeSlot);

    // 1. Cek & kunci slot secara atomik sebelum operasi async (mencegah double booking)
    if (_slotLocks.contains(lockKey)) {
      return 'Jadwal bentrok! Slot $timeSlot untuk $stylistName pada tanggal tersebut sudah dipesan.';
    }
    _slotLocks.add(lockKey);

    try {
      final timeParts = timeSlot.split(':');
      final scheduledDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        int.parse(timeParts[0]),
        int.parse(timeParts[1]),
      );

      final formattedDate =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

      String? eventId;
      if (syncToCalendar) {
        eventId = await _calendarService.addBookingEvent(
          serviceTitle: serviceName,
          stylistName: stylistName,
          startDateTime: scheduledDateTime,
          durationMinutes: durationMinutes,
        );
      }

      // 2. Simpan ke database MySQL via PHP API
      final activeUser = _currentUsername.isNotEmpty
          ? _currentUsername
          : 'Rafi';
      final bookingCode = await _apiService.createBooking(
        username: activeUser,
        role: _currentRole,
        serviceName: serviceName,
        stylistName: stylistName,
        bookingDate: formattedDate,
        timeSlot: timeSlot,
        durationMinutes: durationMinutes,
        price: price,
        googleCalendarEventId: eventId,
      );

      final notifId =
          int.tryParse(bookingCode.replaceFirst('BKG-', '')) ??
          (DateTime.now().millisecondsSinceEpoch ~/ 1000);

      // 3. Tampilkan notifikasi konfirmasi langsung di bilah status
      await _notificationService.showBookingConfirmation(
        id: notifId,
        serviceName: serviceName,
        stylistName: stylistName,
        timeSlot: timeSlot,
      );

      // 4. Jadwalkan notifikasi pengingat 1 jam sebelum layanan
      await _notificationService.scheduleBookingReminder(
        id: notifId,
        serviceName: serviceName,
        bookingTime: scheduledDateTime,
      );

      final newBooking = BookingModel(
        bookingId: bookingCode,
        customerName: activeUser,
        serviceName: serviceName,
        stylistName: stylistName,
        bookingDateTime: scheduledDateTime,
        price: price,
        status: 'Confirmed',
        googleCalendarEventId: eventId,
      );

      _bookings.insert(0, newBooking);
      notifyListeners();
      return null; // null = berhasil
    } catch (e) {
      // Lepas kunci slot jika terjadi kegagalan sistem atau bentrok di database
      _slotLocks.remove(lockKey);
      debugPrint("Error saat createBooking: $e");
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  // Fitur Batal / Hapus Booking + melepas slot-lock + hapus dari MySQL
  Future<bool> cancelBooking(String bookingId) async {
    try {
      final index = _bookings.indexWhere((item) => item.bookingId == bookingId);
      if (index == -1) return false;

      final targetBooking = _bookings[index];

      // Hapus data dari database MySQL terlebih dahulu
      await _apiService.deleteBooking(bookingId);

      if (targetBooking.googleCalendarEventId != null) {
        await _calendarService.deleteBookingEvent(
          targetBooking.googleCalendarEventId!,
        );
      }

      final rawIdString = bookingId.replaceFirst('BKG-', '');
      final notifId = int.tryParse(rawIdString);
      if (notifId != null) {
        await _notificationService.cancelNotification(notifId);
      }

      // Lepas kunci slot agar jam tersebut bisa dipesan kembali
      final dt = targetBooking.bookingDateTime;
      final timeSlot =
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      final lockKey = _buildSlotLockKey(
        targetBooking.stylistName,
        dt,
        timeSlot,
      );
      _slotLocks.remove(lockKey);

      _bookings.removeAt(index);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Error saat cancelBooking: $e");
      return false;
    }
  }
}
