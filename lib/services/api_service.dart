import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef JsonMap = Map<String, dynamic>;

class ApiService {
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://localhost/salon_api';
    } else if (Platform.isAndroid) {
      return 'http://10.0.2.2/salon_api';
    }
    return 'http://localhost/salon_api';
  }

  /// Login ke database untuk mendapatkan data user dan role (Pengguna / Admin)
  Future<JsonMap> login(String username) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login.php'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username.trim()}),
    );

    final body = jsonDecode(response.body) as JsonMap;
    if (response.statusCode == 200 && body['success'] == true) {
      return body['user'] as JsonMap;
    }
    throw Exception(body['message'] ?? 'Login gagal.');
  }

  /// Ambil daftar booking dari database (Admin lihat semua, Pengguna lihat miliknya)
  Future<List<JsonMap>> fetchBookings({
    required String username,
    required String role,
  }) async {
    final uri = Uri.parse('$baseUrl/booking_api.php')
        .replace(queryParameters: {'username': username, 'role': role});

    final response = await http.get(uri);
    final body = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 200 && body['success'] == true) {
      final rawList = (body['data'] as List?) ?? [];
      return rawList.map((item) => item as JsonMap).toList();
    }
    throw Exception(body['message'] ?? 'Gagal mengambil data reservasi.');
  }

  /// Simpan booking baru ke database MySQL
  Future<String> createBooking({
    required String username,
    required String role,
    required String serviceName,
    required String stylistName,
    required String bookingDate,
    required String timeSlot,
    required int durationMinutes,
    required double price,
    String? googleCalendarEventId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/booking_api.php'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'role': role,
        'service_name': serviceName,
        'stylist_name': stylistName,
        'booking_date': bookingDate,
        'time_slot': timeSlot,
        'duration_minutes': durationMinutes,
        'price': price,
        'google_calendar_event_id': googleCalendarEventId,
      }),
    );

    final body = jsonDecode(response.body) as JsonMap;
    if (response.statusCode == 200 && body['success'] == true) {
      return body['booking_id'].toString();
    }
    throw Exception(body['message'] ?? 'Gagal menyimpan reservasi.');
  }

  /// Hapus / batalkan booking di database MySQL
  Future<void> deleteBooking(String bookingCode) async {
    final uri = Uri.parse('$baseUrl/booking_api.php')
        .replace(queryParameters: {'booking_id': bookingCode});

    final response = await http.delete(uri);
    final body = jsonDecode(response.body) as JsonMap;

    if (response.statusCode != 200 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Gagal menghapus reservasi.');
    }
  }
}
