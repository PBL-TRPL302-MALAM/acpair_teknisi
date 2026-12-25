import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/order_data.dart';
import 'location_service.dart';

class ApiResponse {
  final bool success;
  final String message;
  final Map<String, dynamic>? data;
  final int? statusCode;

  const ApiResponse({
    required this.success,
    required this.message,
    this.data,
    this.statusCode,
  });
}

class ApiService {
  ApiService._();

  static const Duration _timeout = Duration(seconds: 15);

  /// Callback global ketika token autentikasi tidak valid atau telah kedaluwarsa.
  static Future<void> Function(String message)? onSessionExpired;
  static bool _isHandlingSessionExpired = false;
  static bool _isLoggingOut = false;

  static bool _isTokenInvalidOrExpired(
    int statusCode,
    Map<String, dynamic> body,
  ) {
    if (statusCode == 401) return true;
    final bool isErrorResponse =
        statusCode >= 400 || body['success'] == false;
    if (!isErrorResponse) return false;

    final String msg = _extractErrorMessage(body, '').toLowerCase();
    return msg.contains('unauthenticated') ||
        msg.contains('token tidak valid') ||
        msg.contains('invalid token') ||
        msg.contains('token kedaluwarsa') ||
        msg.contains('token kadaluarsa') ||
        msg.contains('token expired') ||
        msg.contains('expired token') ||
        msg.contains('sesi berakhir') ||
        msg.contains('sesi anda telah berakhir') ||
        msg.contains('session expired');
  }

  static Future<bool> _handleUnauthorizedIfNeeded(
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    if (!_isTokenInvalidOrExpired(statusCode, body)) {
      return false;
    }

    final String rawMsg = _extractErrorMessage(body, '').trim();
    final bool isGenericUnauth = rawMsg.isEmpty ||
        rawMsg.toLowerCase() == 'unauthenticated' ||
        rawMsg.toLowerCase() == 'unauthenticated.';
    final String userMessage = isGenericUnauth
        ? 'Sesi Anda telah berakhir atau token tidak valid. Silakan login ulang.'
        : rawMsg;

    if (_isLoggingOut) {
      return true;
    }

    if (!_isHandlingSessionExpired) {
      _isHandlingSessionExpired = true;
      try {
        await clearSession();
        OrderState().clearTechnicianSession();
        await onSessionExpired?.call(userMessage);
      } finally {
        Future<void>.delayed(const Duration(seconds: 2), () {
          _isHandlingSessionExpired = false;
        });
      }
    }
    return true;
  }

  /// Base URL Backend REST API Laravel
  static String get baseUrl => ApiConfig.apiBaseUrl;

  /// Normalisasi nomor HP Indonesia agar konsisten (format 08xxxxxxxxxx)
  static String normalizePhone(String raw) {
    String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('62')) {
      digits = '0${digits.substring(2)}';
    } else if (digits.isNotEmpty && !digits.startsWith('0')) {
      digits = '0$digits';
    }
    return digits;
  }

  static Map<String, String> _headers({String? token}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Map<String, dynamic> _tryDecodeJson(String source) {
    if (source.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return <String, dynamic>{'data': decoded};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static String _extractErrorMessage(
    Map<String, dynamic> body,
    String fallback,
  ) {
    String? firstValidationError;
    final dynamic errors = body['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final dynamic firstVal = errors.values.first;
      if (firstVal is List && firstVal.isNotEmpty) {
        firstValidationError = firstVal.first.toString();
      } else if (firstVal != null) {
        firstValidationError = firstVal.toString();
      }
    }

    final String message = (body['message'] ?? '').toString().trim();
    if (message.isNotEmpty) {
      if (firstValidationError != null &&
          !message.contains(firstValidationError) &&
          message.toLowerCase().contains('valid')) {
        return '$message: $firstValidationError';
      }
      return message;
    }

    return firstValidationError ?? fallback;
  }

  static double _toDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? fallback;
  }

  static int _toInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? fallback;
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    return <dynamic>[];
  }

  /// POST /auth/otp/send
  static Future<ApiResponse> sendRegistrationOtp({
    required String email,
    String purpose = 'register',
    bool resend = false,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/otp/send');
    final String normalizedEmail = email.trim().toLowerCase();

    try {
      final response = await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'email': normalizedEmail,
              'role': 'teknisi',
              'purpose': purpose,
              'resend': resend,
            }),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final Map<String, dynamic> data =
          Map<String, dynamic>.from(_asMap(body['data']) ?? body);
      final String errorCode = (body['code'] ?? '').toString().trim();
      if (errorCode.isNotEmpty) {
        data['code'] = errorCode;
      }
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] != false;

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ?? 'Kode OTP berhasil dikirim ke email Anda.')
              .toString(),
          data: data,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal mengirim kode OTP (kode ${response.statusCode}).',
        ),
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server untuk mengirim OTP: $e',
      );
    }
  }

  /// Mengekstrak `otp_verified_token` dari response `/auth/otp/verify`
  /// dengan prioritas `data['otp_verified_token']` dan root `body['otp_verified_token']`
  /// sebelum fallback ke key token lama (`token` / `verification_token`).
  @visibleForTesting
  static String extractOtpVerifiedToken(
    Map<String, dynamic> body, [
    Map<String, dynamic>? data,
  ]) {
    final Map<String, dynamic> resolvedData =
        data ?? _asMap(body['data']) ?? <String, dynamic>{};
    final List<dynamic> candidates = [
      resolvedData['otp_verified_token'],
      body['otp_verified_token'],
      resolvedData['token'],
      body['token'],
      resolvedData['verification_token'],
      body['verification_token'],
    ];
    for (final candidate in candidates) {
      final String value = (candidate ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static String _formatErrorWithStatusCode(
    Map<String, dynamic> body,
    int statusCode,
    String fallback,
  ) {
    final String message = _extractErrorMessage(body, fallback).trim();
    if (statusCode <= 0) return message;
    final String lower = message.toLowerCase();
    if (lower.contains('kode $statusCode') ||
        lower.contains('status $statusCode') ||
        lower.contains('($statusCode)')) {
      return message;
    }
    return '$message (kode $statusCode)';
  }

  /// POST /auth/otp/verify
  static Future<ApiResponse> verifyRegistrationOtp({
    required String email,
    required String otp,
    String purpose = 'register',
  }) async {
    final uri = Uri.parse('$baseUrl/auth/otp/verify');
    final String normalizedEmail = email.trim().toLowerCase();

    try {
      final response = await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'email': normalizedEmail,
              'otp': otp.trim(),
              'role': 'teknisi',
              'purpose': purpose,
            }),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final Map<String, dynamic> data =
          Map<String, dynamic>.from(_asMap(body['data']) ?? <String, dynamic>{});
      final String errorCode = (body['code'] ?? '').toString().trim();
      if (errorCode.isNotEmpty) {
        data['code'] = errorCode;
      }
      final String resolvedToken = extractOtpVerifiedToken(body, data);
      if (resolvedToken.isNotEmpty) {
        data['otp_verified_token'] = resolvedToken;
      }

      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] == true;

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ?? 'Email berhasil diverifikasi.').toString(),
          data: data,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _formatErrorWithStatusCode(
          body,
          response.statusCode,
          'Verifikasi kode OTP gagal (kode ${response.statusCode}).',
        ),
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server untuk verifikasi OTP: $e',
      );
    }
  }

  /// POST /auth/reset-pin
  static Future<ApiResponse> resetPinTeknisi({
    required String email,
    required String otpVerifiedToken,
    required String newPin,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/reset-pin');
    final String normalizedEmail = email.trim().toLowerCase();

    try {
      final response = await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'email': normalizedEmail,
              'role': 'teknisi',
              'otp_verified_token': otpVerifiedToken.trim(),
              'pin': newPin.trim(),
            }),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final Map<String, dynamic> data =
          _asMap(body['data']) ?? <String, dynamic>{};
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] == true;

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ??
                  'PIN berhasil diatur ulang. Silakan login menggunakan nomor telepon dan PIN baru Anda.')
              .toString(),
          data: data,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _formatErrorWithStatusCode(
          body,
          response.statusCode,
          'Gagal mengatur ulang PIN (kode ${response.statusCode}).',
        ),
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server untuk reset PIN: $e',
      );
    }
  }

  /// Membangun [http.MultipartRequest] untuk endpoint `POST /auth/register/teknisi`.
  @visibleForTesting
  static Future<http.MultipartRequest> buildRegisterTeknisiMultipartRequest({
    required Uri uri,
    required Map<String, String> fields,
    String? fotoKameraDepanPath,
    String? dokumenVerifikasiPath,
    String? dokumenPendukungPath,
  }) async {
    final request = http.MultipartRequest('POST', uri)
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields);

    final String? trimmedKameraDepanPath = fotoKameraDepanPath?.trim();
    final String? trimmedVerifikasiPath = dokumenVerifikasiPath?.trim();
    final String? trimmedPendukungPath = dokumenPendukungPath?.trim();

    if (!kIsWeb &&
        trimmedKameraDepanPath != null &&
        trimmedKameraDepanPath.isNotEmpty &&
        File(trimmedKameraDepanPath).existsSync()) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'foto_kamera_depan',
          trimmedKameraDepanPath,
        ),
      );
    }
    if (!kIsWeb &&
        trimmedVerifikasiPath != null &&
        trimmedVerifikasiPath.isNotEmpty &&
        File(trimmedVerifikasiPath).existsSync()) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'dokumen_verifikasi',
          trimmedVerifikasiPath,
        ),
      );
    }
    if (!kIsWeb &&
        trimmedPendukungPath != null &&
        trimmedPendukungPath.isNotEmpty &&
        File(trimmedPendukungPath).existsSync()) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'dokumen_pendukung',
          trimmedPendukungPath,
        ),
      );
    }

    return request;
  }

  /// POST /auth/register/teknisi
  static Future<ApiResponse> registerTeknisi({
    required String nama,
    required String noTelepon,
    required String email,
    required String otpVerifiedToken,
    required String pin,
    required String domisiliKota,
    required String kompetensi,
    int? teknisiId,
    double? latitude,
    double? longitude,
    String? fotoKameraDepanPath,
    String? dokumenVerifikasiPath,
    String? dokumenPendukungPath,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/register/teknisi');
    final bool hasCoords = latitude != null &&
        longitude != null &&
        !latitude.isNaN &&
        !longitude.isNaN &&
        latitude.abs() > 0.0001 &&
        longitude.abs() > 0.0001;
    final Map<String, String> fields = {
      'nama': nama.trim(),
      'no_telepon': normalizePhone(noTelepon),
      'email': email.trim().toLowerCase(),
      'otp_verified_token': otpVerifiedToken.trim(),
      'pin': pin.trim(),
      'domisili_kota': domisiliKota.trim(),
      'kompetensi': kompetensi.trim(),
      if (teknisiId != null && teknisiId > 0)
        'teknisi_id': teknisiId.toString(),
      if (hasCoords) 'latitude': latitude.toString(),
      if (hasCoords) 'longitude': longitude.toString(),
      if (hasCoords) 'lat_terakhir': latitude.toString(),
      if (hasCoords) 'lng_terakhir': longitude.toString(),
    };

    try {
      final http.Response response;
      final request = await buildRegisterTeknisiMultipartRequest(
        uri: uri,
        fields: fields,
        fotoKameraDepanPath: fotoKameraDepanPath,
        dokumenVerifikasiPath: dokumenVerifikasiPath,
        dokumenPendukungPath: dokumenPendukungPath,
      );

      if (request.files.isNotEmpty) {
        final streamedResponse = await request.send().timeout(_timeout);
        response = await http.Response.fromStream(streamedResponse);
      } else {
        response = await http
            .post(
              uri,
              headers: _headers(),
              body: jsonEncode(fields),
            )
            .timeout(_timeout);
      }

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] == true;

      if (isSuccess) {
        final String message = (body['message'] ??
                'Registrasi berhasil, akun menunggu verifikasi Admin')
            .toString();
        return ApiResponse(
          success: true,
          message: message,
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _formatErrorWithStatusCode(
          body,
          response.statusCode,
          'Pendaftaran gagal (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// POST /teknisi/{id}/reapply
  /// Mengajukan ulang pendaftaran teknisi yang ditolak dengan menyertakan
  /// PIN keamanan dan/atau Bearer token autentikasi yang sesuai.
  static Future<ApiResponse> reapplyTeknisi({
    required int teknisiId,
    required String nama,
    required String noTelepon,
    required String email,
    required String otpVerifiedToken,
    required String pin,
    required String domisiliKota,
    required String kompetensi,
    String? token,
    double? latitude,
    double? longitude,
    String? fotoKameraDepanPath,
    String? dokumenVerifikasiPath,
    String? dokumenPendukungPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final String explicitToken = (token ?? '').trim();
    final String pendingToken = OrderState().pendingVerificationToken.trim();
    final String savedToken = (prefs.getString('token') ?? '').trim();
    final String resolvedToken = explicitToken.isNotEmpty
        ? explicitToken
        : (pendingToken.isNotEmpty ? pendingToken : savedToken);
    final String cleanPin = pin.trim();

    if (teknisiId <= 0) {
      return const ApiResponse(
        success: false,
        message: 'ID teknisi tidak valid untuk pengajuan ulang.',
      );
    }

    if (cleanPin.isEmpty && resolvedToken.isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'PIN atau token autentikasi diperlukan untuk pengajuan ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/teknisi/$teknisiId/reapply');
    final bool hasCoords = latitude != null &&
        longitude != null &&
        !latitude.isNaN &&
        !longitude.isNaN &&
        latitude.abs() > 0.0001 &&
        longitude.abs() > 0.0001;

    final Map<String, String> fields = {
      'nama': nama.trim(),
      'no_telepon': normalizePhone(noTelepon),
      'email': email.trim().toLowerCase(),
      'otp_verified_token': otpVerifiedToken.trim(),
      if (cleanPin.isNotEmpty) 'pin': cleanPin,
      'domisili_kota': domisiliKota.trim(),
      'kompetensi': kompetensi.trim(),
      'teknisi_id': teknisiId.toString(),
      if (hasCoords) 'latitude': latitude.toString(),
      if (hasCoords) 'longitude': longitude.toString(),
      if (hasCoords) 'lat_terakhir': latitude.toString(),
      if (hasCoords) 'lng_terakhir': longitude.toString(),
    };

    try {
      final http.Response response;
      final request = await buildRegisterTeknisiMultipartRequest(
        uri: uri,
        fields: fields,
        fotoKameraDepanPath: fotoKameraDepanPath,
        dokumenVerifikasiPath: dokumenVerifikasiPath,
        dokumenPendukungPath: dokumenPendukungPath,
      );
      if (resolvedToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $resolvedToken';
      }

      if (request.files.isNotEmpty) {
        final streamedResponse = await request.send().timeout(_timeout);
        response = await http.Response.fromStream(streamedResponse);
      } else {
        response = await http
            .post(
              uri,
              headers: _headers(
                token: resolvedToken.isNotEmpty ? resolvedToken : null,
              ),
              body: jsonEncode(fields),
            )
            .timeout(_timeout);
      }

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] != false;

      if (isSuccess) {
        final String message = (body['message'] ??
                'Pengajuan ulang berhasil dikirim, akun menunggu verifikasi Admin.')
            .toString();
        return ApiResponse(
          success: true,
          message: message,
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _formatErrorWithStatusCode(
          body,
          response.statusCode,
          'Pengajuan ulang gagal (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  static bool isDeactivatedAvailability(dynamic rawAvailability, {String? rawMessage}) {
    final String s = (rawAvailability ?? '').toString().trim().toLowerCase();
    if (s == 'nonaktif' ||
        s == 'non_aktif' ||
        s == 'inactive' ||
        s == 'dinonaktifkan' ||
        s == 'suspended') {
      return true;
    }
    final String msg = (rawMessage ?? '').toString().trim().toLowerCase();
    if (msg.contains('dinonaktifkan') ||
        msg.contains('status nonaktif') ||
        msg.contains('akun nonaktif') ||
        msg.contains('sedang nonaktif')) {
      return true;
    }
    return false;
  }

  static String normalizeVerificationStatus(dynamic rawStatus, {String? rawMessage}) {
    final String s = (rawStatus ?? '').toString().trim().toLowerCase();
    if (s == 'disetujui' ||
        s == 'approved' ||
        s == 'aktif' ||
        s == 'active' ||
        s == 'verified' ||
        s == 'terverifikasi') {
      return 'disetujui';
    }
    if (s == 'menunggu' ||
        s == 'pending' ||
        s == 'waiting' ||
        s == 'menunggu_verifikasi' ||
        s == 'belum_diverifikasi' ||
        s == 'unverified') {
      return 'menunggu';
    }
    if (s == 'ditolak' || s == 'rejected' || s == 'tolak') {
      return 'ditolak';
    }

    final String msg = (rawMessage ?? '').toString().trim().toLowerCase();
    if (msg.contains('menunggu verifikasi') ||
        msg.contains('belum diverifikasi') ||
        msg.contains('sedang diverifikasi') ||
        msg.contains('pending')) {
      return 'menunggu';
    }
    if (msg.contains('ditolak') || msg.contains('rejected')) {
      return 'ditolak';
    }
    return '';
  }

  /// POST /auth/login
  static Future<ApiResponse> loginTeknisi({
    required String noTelepon,
    required String pin,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login');
    final normalizedPhone = normalizePhone(noTelepon);

    try {
      final response = await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'no_telepon': normalizedPhone,
              'pin': pin.trim(),
              'role': 'teknisi',
            }),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final Map<String, dynamic> dataMap =
          _asMap(body['data']) ?? <String, dynamic>{};

      final Map<String, dynamic> userMap = _asMap(dataMap['teknisi']) ??
          _asMap(dataMap['user']) ??
          _asMap(body['teknisi']) ??
          _asMap(body['user']) ??
          ((dataMap.containsKey('id') ||
                  dataMap.containsKey('nama') ||
                  dataMap.containsKey('status_verifikasi'))
              ? dataMap
              : <String, dynamic>{});

      final Map<String, dynamic>? nestedTeknisi = _asMap(userMap['teknisi']);

      final int id = _toInt(
        nestedTeknisi?['id'] ??
            userMap['teknisi_id'] ??
            userMap['id'] ??
            dataMap['id'] ??
            body['id'],
      );

      final String nama = (userMap['nama'] ??
              userMap['name'] ??
              nestedTeknisi?['nama'] ??
              dataMap['nama'] ??
              'Teknisi')
          .toString();

      final String savedPhone = (userMap['no_telepon'] ??
              userMap['phone'] ??
              nestedTeknisi?['no_telepon'] ??
              dataMap['no_telepon'] ??
              normalizedPhone)
          .toString();

      final String statusKetersediaan =
          (nestedTeknisi?['status_ketersediaan'] ??
                  userMap['status_ketersediaan'] ??
                  dataMap['status_ketersediaan'] ??
                  'offline')
              .toString();

      final String domisiliKota = (nestedTeknisi?['domisili_kota'] ??
              userMap['domisili_kota'] ??
              dataMap['domisili_kota'] ??
              '')
          .toString();

      final String kompetensi = (nestedTeknisi?['kompetensi'] ??
              userMap['kompetensi'] ??
              dataMap['kompetensi'] ??
              '')
          .toString();

      final double ratingRata = _toDouble(
        nestedTeknisi?['rating_rata'] ??
            userMap['rating_rata'] ??
            dataMap['rating_rata'],
        fallback: 0.0,
      );

      final dynamic rawStatusVerifikasi =
          nestedTeknisi?['status_verifikasi'] ??
              userMap['status_verifikasi'] ??
              dataMap['status_verifikasi'] ??
              body['status_verifikasi'] ??
              nestedTeknisi?['status_akun'] ??
              userMap['status_akun'] ??
              dataMap['status_akun'] ??
              body['status_akun'];

      final String extractedMessage = _extractErrorMessage(
        body,
        (body['message'] ?? '').toString(),
      );

      final String normalizedVerifikasi = normalizeVerificationStatus(
        rawStatusVerifikasi,
        rawMessage: extractedMessage,
      );

      final String catatanVerifikasi = (nestedTeknisi?['catatan_verifikasi'] ??
              nestedTeknisi?['alasan_penolakan'] ??
              nestedTeknisi?['alasan_ditolak'] ??
              nestedTeknisi?['catatan_admin'] ??
              userMap['catatan_verifikasi'] ??
              userMap['alasan_penolakan'] ??
              userMap['alasan_ditolak'] ??
              userMap['catatan_admin'] ??
              dataMap['catatan_verifikasi'] ??
              dataMap['alasan_penolakan'] ??
              body['catatan_verifikasi'] ??
              body['alasan_penolakan'] ??
              '')
          .toString()
          .trim();

      final bool isHttpSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] == true;

      final bool isNonaktif = isDeactivatedAvailability(
        statusKetersediaan,
        rawMessage: extractedMessage,
      );

      // Jika akun teknisi sedang berstatus nonaktif (status_ketersediaan == 'nonaktif')
      if (isNonaktif && normalizedVerifikasi != 'menunggu' && normalizedVerifikasi != 'ditolak') {
        final String rawToken = (body['token'] ??
                body['access_token'] ??
                dataMap['token'] ??
                dataMap['access_token'] ??
                '')
            .toString()
            .trim();

        return ApiResponse(
          success: true,
          message: extractedMessage.isNotEmpty
              ? extractedMessage
              : 'Akun mitra teknisi Anda sedang dinonaktifkan oleh Admin.',
          data: {
            'token': rawToken,
            'id': id,
            'nama': nama,
            'no_telepon': savedPhone,
            'pin': pin.trim(),
            'status_verifikasi': normalizedVerifikasi.isNotEmpty
                ? normalizedVerifikasi
                : 'disetujui',
            'status_ketersediaan': 'nonaktif',
            'domisili_kota': domisiliKota,
            'kompetensi': kompetensi,
            'rating_rata': ratingRata,
            'catatan_verifikasi': catatanVerifikasi,
          },
          statusCode: response.statusCode,
        );
      }

      // Jika kredensial valid namun status verifikasi masih 'menunggu' (baik HTTP 200 maupun 403)
      if (normalizedVerifikasi == 'menunggu') {
        final String rawToken = (body['token'] ??
                body['access_token'] ??
                dataMap['token'] ??
                dataMap['access_token'] ??
                '')
            .toString()
            .trim();

        return ApiResponse(
          success: true,
          message: extractedMessage.isNotEmpty
              ? extractedMessage
              : 'Akun Anda sedang menunggu verifikasi Admin.',
          data: {
            'token': rawToken,
            'id': id,
            'nama': nama,
            'no_telepon': savedPhone,
            'pin': pin.trim(),
            'status_verifikasi': 'menunggu',
            'status_ketersediaan': 'offline',
            'domisili_kota': domisiliKota,
            'kompetensi': kompetensi,
            'rating_rata': ratingRata,
            'catatan_verifikasi': catatanVerifikasi,
          },
          statusCode: response.statusCode,
        );
      }

      // Jika status verifikasi 'ditolak'
      if (normalizedVerifikasi == 'ditolak') {
        final String rawToken = (body['token'] ??
                body['access_token'] ??
                dataMap['token'] ??
                dataMap['access_token'] ??
                '')
            .toString()
            .trim();

        return ApiResponse(
          success: false,
          message: extractedMessage.isNotEmpty
              ? extractedMessage
              : 'Pendaftaran akun teknisi Anda ditolak oleh Admin.',
          data: {
            if (rawToken.isNotEmpty) 'token': rawToken,
            'id': id,
            'nama': nama,
            'no_telepon': savedPhone,
            'pin': pin.trim(),
            'status_verifikasi': 'ditolak',
            'domisili_kota': domisiliKota,
            'kompetensi': kompetensi,
            'catatan_verifikasi': catatanVerifikasi,
          },
          statusCode: response.statusCode,
        );
      }

      if (isHttpSuccess) {
        final String rawToken = (body['token'] ??
                body['access_token'] ??
                dataMap['token'] ??
                dataMap['access_token'] ??
                '')
            .toString()
            .trim();

        if (rawToken.isEmpty) {
          return ApiResponse(
            success: false,
            message: 'Token autentikasi tidak diterima dari server. Silakan coba lagi.',
            data: body,
            statusCode: response.statusCode,
          );
        }

        final String token = rawToken;

        final dynamic rawLat = nestedTeknisi?['lat_terakhir'] ??
            nestedTeknisi?['latitude'] ??
            nestedTeknisi?['lokasi_lat'] ??
            userMap['lat_terakhir'] ??
            userMap['latitude'] ??
            userMap['lokasi_lat'] ??
            dataMap['lat_terakhir'] ??
            dataMap['latitude'];
        final dynamic rawLng = nestedTeknisi?['lng_terakhir'] ??
            nestedTeknisi?['longitude'] ??
            nestedTeknisi?['lokasi_lng'] ??
            userMap['lng_terakhir'] ??
            userMap['longitude'] ??
            userMap['lokasi_lng'] ??
            dataMap['lng_terakhir'] ??
            dataMap['longitude'];
        final double? latTerakhir =
            rawLat != null ? _toDouble(rawLat, fallback: 0.0) : null;
        final double? lngTerakhir =
            rawLng != null ? _toDouble(rawLng, fallback: 0.0) : null;

        await saveApprovedSession(
          token: token,
          id: id,
          nama: nama,
          noTelepon: savedPhone,
          statusKetersediaan: statusKetersediaan,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
          ratingRata: ratingRata,
          latTerakhir: latTerakhir,
          lngTerakhir: lngTerakhir,
        );

        final String message =
            (body['message'] ?? 'Login berhasil! Selamat datang, $nama.')
                .toString();

        return ApiResponse(
          success: true,
          message: message,
          data: {
            'token': token,
            'id': id,
            'nama': nama,
            'no_telepon': savedPhone,
            'status_verifikasi': 'disetujui',
            'status_ketersediaan': statusKetersediaan,
            'domisili_kota': domisiliKota,
            'kompetensi': kompetensi,
            'rating_rata': ratingRata,
            if (latTerakhir != null && latTerakhir.abs() > 0.0001)
              'lat_terakhir': latTerakhir,
            if (lngTerakhir != null && lngTerakhir.abs() > 0.0001)
              'lng_terakhir': lngTerakhir,
          },
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Login gagal (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// Menyimpan sesi teknisi yang sudah disetujui (`disetujui`) ke SharedPreferences.
  static Future<void> saveApprovedSession({
    required String token,
    required int id,
    required String nama,
    required String noTelepon,
    required String statusKetersediaan,
    String domisiliKota = '',
    String kompetensi = '',
    double ratingRata = 0.0,
    double? latTerakhir,
    double? lngTerakhir,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (token.trim().isNotEmpty) {
      _isHandlingSessionExpired = false;
      await prefs.setString('token', token.trim());
    }
    if (id > 0) {
      await prefs.setInt('id', id);
      await prefs.setInt('user_id', id);
    }
    await prefs.setString('role', 'teknisi');
    await prefs.setString('nama', nama);
    await prefs.setString('no_telepon', noTelepon);
    await prefs.setString('status_verifikasi', 'disetujui');
    await prefs.setString('status_ketersediaan', statusKetersediaan);
    await prefs.setString('domisili_kota', domisiliKota);
    await prefs.setString('kompetensi', kompetensi);
    await prefs.setDouble('rating_rata', ratingRata);
    if (latTerakhir != null &&
        lngTerakhir != null &&
        latTerakhir.abs() > 0.0001 &&
        lngTerakhir.abs() > 0.0001) {
      await prefs.setDouble('last_latitude', latTerakhir);
      await prefs.setDouble('last_longitude', lngTerakhir);
    }
  }

  /// Mengecek status verifikasi akun teknisi ke API Laravel (untuk tombol "Cek Status" di Waiting Room).
  /// 1. Jika `noTelepon` & `pin` tersedia, memanggil `loginTeknisi` (`POST /api/auth/login`).
  /// 2. Jika `teknisiId > 0`, juga memeriksa `GET /api/teknisi/{id}/dashboard` atau `GET /api/teknisi/{id}`.
  static Future<ApiResponse> checkTechnicianVerificationStatus({
    int? teknisiId,
    String? noTelepon,
    String? pin,
    String? token,
  }) async {
    final String cleanPhone = (noTelepon ?? '').trim();
    final String cleanPin = (pin ?? '').trim();

    if (cleanPhone.isNotEmpty && cleanPin.length == 6) {
      final loginRes = await loginTeknisi(
        noTelepon: cleanPhone,
        pin: cleanPin,
      );
      final String verifStatus =
          (loginRes.data?['status_verifikasi'] ?? '').toString().toLowerCase();
      final String availStatus =
          (loginRes.data?['status_ketersediaan'] ?? '').toString().toLowerCase();
      if (availStatus == 'nonaktif' ||
          verifStatus == 'disetujui' ||
          verifStatus == 'menunggu' ||
          verifStatus == 'ditolak') {
        return loginRes;
      }
      if (!loginRes.success && (teknisiId == null || teknisiId <= 0)) {
        return loginRes;
      }
    }

    if (teknisiId != null && teknisiId > 0) {
      final List<Uri> endpoints = [
        Uri.parse('$baseUrl/teknisi/$teknisiId/status'),
      ];

      for (final uri in endpoints) {
        try {
          final res = await http
              .get(uri, headers: _headers(token: token))
              .timeout(const Duration(seconds: 8));
          final body = _tryDecodeJson(res.body);
          if (await _handleUnauthorizedIfNeeded(res.statusCode, body)) {
            return ApiResponse(
              success: false,
              message: _extractErrorMessage(
                body,
                'Sesi Anda telah berakhir. Silakan login ulang.',
              ),
              data: {
                'status_verifikasi': 'menunggu',
                ...body,
              },
              statusCode: res.statusCode,
            );
          }
          if (res.statusCode < 200 || res.statusCode >= 500) continue;
          final Map<String, dynamic> root = _asMap(body['data']) ?? body;
          final Map<String, dynamic> tekMap =
              _asMap(root['teknisi']) ?? _asMap(root['user']) ?? root;

          final dynamic rawStatus = tekMap['status_verifikasi'] ??
              root['status_verifikasi'] ??
              body['status_verifikasi'] ??
              tekMap['status_akun'] ??
              root['status_akun'];
          final String msg = _extractErrorMessage(
            body,
            (body['message'] ?? '').toString(),
          );
          final String status = normalizeVerificationStatus(
            rawStatus,
            rawMessage: msg,
          );
          final String statusKetersediaan =
              (tekMap['status_ketersediaan'] ?? 'offline').toString();
          final bool isNonaktif = isDeactivatedAvailability(
            statusKetersediaan,
            rawMessage: msg,
          );
          final String resolvedStatusVerif = status.isNotEmpty
              ? status
              : (isNonaktif ? 'disetujui' : '');
          if (resolvedStatusVerif.isEmpty) continue;

          final String nama =
              (tekMap['nama'] ?? tekMap['name'] ?? 'Teknisi').toString();
          final String phone =
              (tekMap['no_telepon'] ?? tekMap['phone'] ?? cleanPhone).toString();
          final String domisiliKota =
              (tekMap['domisili_kota'] ?? '').toString();
          final String kompetensi = (tekMap['kompetensi'] ?? '').toString();
          final double ratingRata =
              _toDouble(tekMap['rating_rata'], fallback: 0.0);
          final String catatan = (tekMap['catatan_verifikasi'] ??
                  tekMap['alasan_penolakan'] ??
                  tekMap['catatan_admin'] ??
                  root['catatan_verifikasi'] ??
                  root['alasan_penolakan'] ??
                  '')
              .toString()
              .trim();

          // Jangan pernah mengambil atau menyimpan Bearer token dari GET /teknisi/{id}/status.
          // Token autentikasi hanya diperoleh melalui alur login normal (POST /auth/login).
          return ApiResponse(
            success: resolvedStatusVerif != 'ditolak',
            message: msg.isNotEmpty
                ? msg
                : (isNonaktif
                    ? 'Akun mitra teknisi Anda sedang dinonaktifkan oleh Admin.'
                    : (resolvedStatusVerif == 'disetujui'
                        ? 'Akun teknisi Anda telah disetujui oleh Admin!'
                        : (resolvedStatusVerif == 'ditolak'
                            ? 'Verifikasi akun teknisi ditolak oleh Admin.'
                            : 'Akun Anda masih menunggu verifikasi Admin.'))),
            data: {
              'id': teknisiId,
              'nama': nama,
              'no_telepon': phone,
              'status_verifikasi': resolvedStatusVerif,
              'status_ketersediaan': isNonaktif ? 'nonaktif' : statusKetersediaan,
              'domisili_kota': domisiliKota,
              'kompetensi': kompetensi,
              'rating_rata': ratingRata,
              'catatan_verifikasi': catatan,
            },
            statusCode: res.statusCode,
          );
        } catch (_) {}
      }
    }

    return const ApiResponse(
      success: false,
      message: 'Tidak dapat memeriksa status verifikasi. Pastikan server aktif.',
    );
  }

  /// GET /teknisi/{id}/dashboard
  static Future<ApiResponse> getDashboard({int? teknisiId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final double? lastLat =
        OrderState().technician.latitude ?? prefs.getDouble('last_latitude');
    final double? lastLng =
        OrderState().technician.longitude ?? prefs.getDouble('last_longitude');
    final bool hasValidSavedCoord = lastLat != null &&
        lastLng != null &&
        !lastLat.isNaN &&
        !lastLng.isNaN &&
        lastLat.abs() > 0.0001 &&
        lastLng.abs() > 0.0001;

    final Uri uri = Uri.parse('$baseUrl/teknisi/$resolvedId/dashboard').replace(
      queryParameters: hasValidSavedCoord
          ? <String, String>{
              'latitude': lastLat.toString(),
              'longitude': lastLng.toString(),
            }
          : null,
    );

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] != false;

      if (!isSuccess) {
        await _handleUnauthorizedIfNeeded(response.statusCode, body);
        return ApiResponse(
          success: false,
          message: _extractErrorMessage(
            body,
            'Gagal memuat dashboard (kode ${response.statusCode}).',
          ),
          data: body,
          statusCode: response.statusCode,
        );
      }

      final Map<String, dynamic> root = _asMap(body['data']) ?? body;
      final Map<String, dynamic> teknisiMap = _asMap(root['teknisi']) ??
          _asMap(root['profil']) ??
          _asMap(root['profile']) ??
          _asMap(root['user']) ??
          root;
      final Map<String, dynamic> ringkasanMap = _asMap(root['ringkasan']) ??
          _asMap(root['summary']) ??
          _asMap(root['statistik']) ??
          root;

      final List<dynamic> pesananTersedia = _asList(
        root['pesanan_tersedia'] ?? root['available_orders'],
      );
      final List<dynamic> pesananAktif = _asList(
        root['pesanan_aktif'] ?? root['active_orders'],
      );

      final bool hasHistoryKey = root.containsKey('riwayat_pesanan') ||
          root.containsKey('pesanan_riwayat') ||
          root.containsKey('pesanan_selesai') ||
          root.containsKey('riwayat') ||
          root.containsKey('history');

      List<dynamic> riwayatPesanan = _asList(
        root['riwayat_pesanan'] ??
            root['pesanan_riwayat'] ??
            root['pesanan_selesai'] ??
            root['riwayat'] ??
            root['history'],
      );

      if (!hasHistoryKey) {
        riwayatPesanan = await _fetchFallbackRiwayat(
          teknisiId: resolvedId,
          token: authToken,
        );
      }

      final String nama = (teknisiMap['nama'] ??
              teknisiMap['name'] ??
              prefs.getString('nama') ??
              'Teknisi')
          .toString();
      final String noTelepon = (teknisiMap['no_telepon'] ??
              teknisiMap['phone'] ??
              prefs.getString('no_telepon') ??
              '')
          .toString();
      final String domisiliKota = (teknisiMap['domisili_kota'] ??
              root['domisili_kota'] ??
              prefs.getString('domisili_kota') ??
              '')
          .toString();
      final String kompetensi = (teknisiMap['kompetensi'] ??
              root['kompetensi'] ??
              prefs.getString('kompetensi') ??
              '')
          .toString();
      final String statusKetersediaan = (teknisiMap['status_ketersediaan'] ??
              root['status_ketersediaan'] ??
              prefs.getString('status_ketersediaan') ??
              'offline')
          .toString();
      final String rawVerif = (teknisiMap['status_verifikasi'] ??
              root['status_verifikasi'] ??
              teknisiMap['status_akun'] ??
              root['status_akun'] ??
              prefs.getString('status_verifikasi') ??
              'disetujui')
          .toString()
          .trim();
      final String normalizedVerif = normalizeVerificationStatus(rawVerif);
      final String statusVerifikasi =
          normalizedVerif.isNotEmpty ? normalizedVerif : 'disetujui';
      final double ratingRata = _toDouble(
        teknisiMap['rating_rata'] ??
            root['rating_rata'] ??
            ringkasanMap['rating_rata'],
        fallback: prefs.getDouble('rating_rata') ?? 0.0,
      );
      final int jumlahUlasan = _toInt(
        teknisiMap['jumlah_ulasan'] ??
            root['jumlah_ulasan'] ??
            ringkasanMap['jumlah_ulasan'],
        fallback: 0,
      );

      final int jumlahPesananMasuk = _toInt(
        ringkasanMap['jumlah_pesanan_masuk'] ?? root['jumlah_pesanan_masuk'],
        fallback: pesananTersedia.length,
      );
      final int jumlahProses = _toInt(
        ringkasanMap['jumlah_proses'] ?? root['jumlah_proses'],
        fallback: pesananAktif.length,
      );
      final int jumlahSelesai = _toInt(
        ringkasanMap['jumlah_selesai'] ?? root['jumlah_selesai'],
        fallback: riwayatPesanan.length,
      );

      final dynamic rawTechLat = teknisiMap['lat_terakhir'] ??
          teknisiMap['latitude'] ??
          teknisiMap['lokasi_lat'] ??
          teknisiMap['lat'] ??
          root['lat_terakhir'] ??
          root['latitude'] ??
          root['lokasi_lat'] ??
          prefs.getDouble('last_latitude');
      final dynamic rawTechLng = teknisiMap['lng_terakhir'] ??
          teknisiMap['longitude'] ??
          teknisiMap['lokasi_lng'] ??
          teknisiMap['lng'] ??
          root['lng_terakhir'] ??
          root['longitude'] ??
          root['lokasi_lng'] ??
          prefs.getDouble('last_longitude');

      final double? techLat =
          rawTechLat != null ? _toDouble(rawTechLat, fallback: 0.0) : null;
      final double? techLng =
          rawTechLng != null ? _toDouble(rawTechLng, fallback: 0.0) : null;
      final bool hasValidTechCoord = techLat != null &&
          techLng != null &&
          techLat.abs() > 0.0001 &&
          techLng.abs() > 0.0001;

      await prefs.setString('nama', nama);
      await prefs.setString('no_telepon', noTelepon);
      await prefs.setString('status_verifikasi', statusVerifikasi);
      await prefs.setString('status_ketersediaan', statusKetersediaan);
      await prefs.setString('domisili_kota', domisiliKota);
      await prefs.setString('kompetensi', kompetensi);
      await prefs.setDouble('rating_rata', ratingRata);
      if (hasValidTechCoord) {
        await prefs.setDouble('last_latitude', techLat);
        await prefs.setDouble('last_longitude', techLng);
      }

      return ApiResponse(
        success: true,
        message: (body['message'] ?? 'Dashboard berhasil dimuat.').toString(),
        data: {
          'id': resolvedId,
          'nama': nama,
          'no_telepon': noTelepon,
          'domisili_kota': domisiliKota,
          'kompetensi': kompetensi,
          'status_verifikasi': statusVerifikasi,
          'status_ketersediaan': statusKetersediaan,
          'rating_rata': ratingRata,
          'jumlah_ulasan': jumlahUlasan,
          'jumlah_pesanan_masuk': jumlahPesananMasuk,
          'jumlah_proses': jumlahProses,
          'jumlah_selesai': jumlahSelesai,
          if (hasValidTechCoord) 'lat_terakhir': techLat,
          if (hasValidTechCoord) 'lng_terakhir': techLng,
          if (hasValidTechCoord) 'latitude': techLat,
          if (hasValidTechCoord) 'longitude': techLng,
          'pesanan_tersedia': pesananTersedia,
          'pesanan_aktif': pesananAktif,
          'riwayat_pesanan': riwayatPesanan,
        },
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  static Future<List<dynamic>> _fetchFallbackRiwayat({
    required int teknisiId,
    required String token,
  }) async {
    final Uri uri = Uri.parse('$baseUrl/teknisi/$teknisiId/orders');
    try {
      final response = await http
          .get(uri, headers: _headers(token: token))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _handleUnauthorizedIfNeeded(
          response.statusCode,
          _tryDecodeJson(response.body),
        );
        return <dynamic>[];
      }

      final body = _tryDecodeJson(response.body);
      final dynamic rawData = body['data'] ?? body['orders'] ?? body['riwayat'];
      if (rawData is List) {
        return rawData.where((item) {
          final map = _asMap(item);
          final status = (map?['status'] ?? map?['status_order'] ?? '')
              .toString()
              .toLowerCase();
          return status == 'selesai' ||
              status == 'completed' ||
              status == 'dibatalkan' ||
              status == 'batal' ||
              status == 'cancelled';
        }).toList();
      }
    } catch (_) {}
    return <dynamic>[];
  }

  /// GET /orders/available
  static Future<ApiResponse> getAvailableOrders({
    int? teknisiId,
    double? latitude,
    double? longitude,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    if (authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final Map<String, String> query = <String, String>{};
    if (resolvedId > 0) {
      query['teknisi_id'] = '$resolvedId';
    }
    final double? lat =
        latitude ?? OrderState().technician.latitude ?? prefs.getDouble('last_latitude');
    final double? lng =
        longitude ?? OrderState().technician.longitude ?? prefs.getDouble('last_longitude');
    if (lat != null &&
        lng != null &&
        !lat.isNaN &&
        !lng.isNaN &&
        lat.abs() > 0.0001 &&
        lng.abs() > 0.0001) {
      query['latitude'] = lat.toString();
      query['longitude'] = lng.toString();
    }

    final uri = Uri.parse('$baseUrl/orders/available').replace(
      queryParameters: query.isNotEmpty ? query : null,
    );

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final Map<String, dynamic>? dataMap = _asMap(body['data']);
        final List<dynamic> orders = _asList(
          body['data'] is List
              ? body['data']
              : (dataMap?['orders'] ??
                  dataMap?['available_orders'] ??
                  dataMap?['pesanan_tersedia'] ??
                  body['orders'] ??
                  body['available_orders'] ??
                  body['pesanan_tersedia']),
        );

        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Daftar pesanan tersedia berhasil dimuat.')
                  .toString(),
          data: <String, dynamic>{'orders': orders},
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat pesanan tersedia (kode ${response.statusCode}).',
        ),
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// GET /teknisi/{id}/orders
  static Future<ApiResponse> getTechnicianOrders({int? teknisiId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/teknisi/$resolvedId/orders');

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final dynamic rawData = body['data'];
        List<dynamic> orders = <dynamic>[];
        if (rawData is List) {
          orders = rawData;
        } else if (rawData is Map) {
          orders = _asList(
            rawData['orders'] ??
                rawData['riwayat'] ??
                rawData['riwayat_pesanan'] ??
                rawData['data'],
          );
        } else {
          orders = _asList(
            body['orders'] ?? body['riwayat'] ?? body['riwayat_pesanan'],
          );
        }

        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Daftar pesanan teknisi berhasil dimuat.')
                  .toString(),
          data: {'orders': orders},
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat riwayat pesanan (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// GET /teknisi/{id}/rating
  static Future<ApiResponse> getTechnicianRating({int? teknisiId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/teknisi/$resolvedId/rating');

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final Map<String, dynamic> root = _asMap(body['data']) ?? body;
        final Map<String, dynamic>? teknisiMap = _asMap(root['teknisi']);

        final double ratingRata = _toDouble(
          root['rating_rata'] ??
              root['rata_rata'] ??
              root['average_rating'] ??
              teknisiMap?['rating_rata'],
          fallback: prefs.getDouble('rating_rata') ?? 0.0,
        );

        final List<dynamic> reviews = _asList(
          root['ulasan'] ??
              root['reviews'] ??
              root['ratings'] ??
              root['daftar_ulasan'] ??
              (body['data'] is List ? body['data'] : null),
        );

        final int jumlahUlasan = _toInt(
          root['jumlah_ulasan'] ??
              root['total_ulasan'] ??
              root['total_reviews'] ??
              teknisiMap?['jumlah_ulasan'],
          fallback: reviews.length,
        );

        await prefs.setDouble('rating_rata', ratingRata);

        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Data rating teknisi berhasil dimuat.')
                  .toString(),
          data: {
            'rating_rata': ratingRata,
            'jumlah_ulasan': jumlahUlasan,
            'reviews': reviews,
          },
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat data rating (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// PATCH /teknisi/{id}/status
  static Future<ApiResponse> updateStatusKetersediaan({
    required int id,
    required String statusKetersediaan,
    double? latitude,
    double? longitude,
    String? token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final String authToken = token ?? prefs.getString('token') ?? '';
    final double? resolvedLat = latitude ??
        OrderState().technician.latitude ??
        prefs.getDouble('last_latitude');
    final double? resolvedLng = longitude ??
        OrderState().technician.longitude ??
        prefs.getDouble('last_longitude');
    final uri = Uri.parse('$baseUrl/teknisi/$id/status');

    final Map<String, dynamic> payload = <String, dynamic>{
      'status_ketersediaan': statusKetersediaan,
    };
    if (resolvedLat != null && resolvedLng != null) {
      payload['latitude'] = resolvedLat;
      payload['longitude'] = resolvedLng;
      payload['lat_terakhir'] = resolvedLat;
      payload['lng_terakhir'] = resolvedLng;
    }

    try {
      final response = await http
          .patch(
            uri,
            headers: _headers(token: authToken),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        await prefs.setString('status_ketersediaan', statusKetersediaan);
        final String message = (body['message'] ??
                (statusKetersediaan == 'online'
                    ? 'Status diubah ke Aktif (Online).'
                    : 'Status diubah ke Istirahat (Offline).'))
            .toString();
        return ApiResponse(
          success: true,
          message: message,
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memperbarui status (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// GET /teknisi/{id}/profil
  static Future<ApiResponse> getTechnicianProfile({int? teknisiId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/teknisi/$resolvedId/profil');

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body['success'] != false;

      if (!isSuccess) {
        await _handleUnauthorizedIfNeeded(response.statusCode, body);
        return ApiResponse(
          success: false,
          message: _extractErrorMessage(
            body,
            'Gagal memuat profil teknisi (kode ${response.statusCode}).',
          ),
          data: body,
          statusCode: response.statusCode,
        );
      }

      final Map<String, dynamic> dataMap = _asMap(body['data']) ?? body;
      final String nama = (dataMap['nama'] ?? prefs.getString('nama') ?? 'Teknisi')
          .toString()
          .trim();
      final String noTelepon =
          (dataMap['no_telepon'] ?? prefs.getString('no_telepon') ?? '')
              .toString()
              .trim();
      final String domisiliKota =
          (dataMap['domisili_kota'] ?? prefs.getString('domisili_kota') ?? '')
              .toString()
              .trim();
      final String kompetensi =
          (dataMap['kompetensi'] ?? prefs.getString('kompetensi') ?? '')
              .toString()
              .trim();
      final String statusVerifikasi = (dataMap['status_verifikasi'] ??
              prefs.getString('status_verifikasi') ??
              'disetujui')
          .toString()
          .trim();
      final String statusKetersediaan = (dataMap['status_ketersediaan'] ??
              prefs.getString('status_ketersediaan') ??
              'offline')
          .toString()
          .trim();
      final double ratingRata = _toDouble(
        dataMap['rating_rata'],
        fallback: prefs.getDouble('rating_rata') ?? 0.0,
      );

      await prefs.remove('profile_override_nama_$resolvedId');
      await prefs.remove('profile_override_phone_$resolvedId');
      await prefs.remove('profile_override_domisili_$resolvedId');
      await prefs.remove('profile_override_kompetensi_$resolvedId');

      await prefs.setString('nama', nama);
      await prefs.setString('no_telepon', noTelepon);
      await prefs.setString('domisili_kota', domisiliKota);
      await prefs.setString('kompetensi', kompetensi);
      await prefs.setString('status_verifikasi', statusVerifikasi);
      await prefs.setString('status_ketersediaan', statusKetersediaan);
      await prefs.setDouble('rating_rata', ratingRata);

      return ApiResponse(
        success: true,
        message: (body['message'] ?? 'Profil teknisi berhasil dimuat.').toString(),
        data: {
          ...dataMap,
          'id': _toInt(dataMap['id'], fallback: resolvedId),
          'nama': nama,
          'no_telepon': noTelepon,
          'domisili_kota': domisiliKota,
          'kompetensi': kompetensi,
          'status_verifikasi': statusVerifikasi,
          'status_ketersediaan': statusKetersediaan,
          'rating_rata': ratingRata,
        },
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// Mengambil metadata dokumen profil teknisi yang tersimpan secara lokal
  static Future<Map<String, String>> getSavedProfileDocuments({
    int? teknisiId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    return <String, String>{
      'ktp_name': prefs.getString('profile_ktp_name_$resolvedId') ??
          prefs.getString('profile_ktp_name') ??
          '',
      'ktp_path': prefs.getString('profile_ktp_path_$resolvedId') ??
          prefs.getString('profile_ktp_path') ??
          '',
      'cert_name': prefs.getString('profile_cert_name_$resolvedId') ??
          prefs.getString('profile_cert_name') ??
          '',
      'cert_path': prefs.getString('profile_cert_path_$resolvedId') ??
          prefs.getString('profile_cert_path') ??
          '',
    };
  }

  /// Memperbarui data profil, kompetensi, dan dokumen pendukung teknisi
  /// (Sinkronisasi ke API backend Laravel + penyimpanan persisten SharedPreferences & OrderState)
  static Future<ApiResponse> updateTechnicianProfile({
    int? teknisiId,
    required String nama,
    required String noTelepon,
    required String domisiliKota,
    required String kompetensi,
    String? dokumenVerifikasiPath,
    String? dokumenVerifikasiName,
    String? dokumenPendukungPath,
    String? dokumenPendukungName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';

    final String cleanNama = nama.trim();
    final String cleanPhone = normalizePhone(noTelepon);
    final String cleanDomisili = domisiliKota.trim();
    final String cleanKompetensi = kompetensi.trim();

    if (cleanNama.isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Nama lengkap tidak boleh kosong.',
      );
    }
    if (cleanPhone.length < 10) {
      return const ApiResponse(
        success: false,
        message: 'Nomor telepon / WhatsApp minimal 10 digit angka.',
      );
    }
    if (cleanDomisili.isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Alamat domisili tidak boleh kosong.',
      );
    }

    final Map<String, String> fields = <String, String>{
      'nama': cleanNama,
      'no_telepon': cleanPhone,
      'domisili_kota': cleanDomisili,
      'kompetensi': cleanKompetensi,
      if (resolvedId > 0) 'teknisi_id': resolvedId.toString(),
    };

    final String? trimmedVerifPath = dokumenVerifikasiPath?.trim();
    final String? trimmedPendukungPath = dokumenPendukungPath?.trim();
    final bool hasVerifFile = !kIsWeb &&
        trimmedVerifPath != null &&
        trimmedVerifPath.isNotEmpty &&
        File(trimmedVerifPath).existsSync();
    final bool hasPendukungFile = !kIsWeb &&
        trimmedPendukungPath != null &&
        trimmedPendukungPath.isNotEmpty &&
        File(trimmedPendukungPath).existsSync();

    bool backendUpdated = false;
    String backendMessage = '';
    String? backendErrorMessage;
    int? backendErrorStatusCode;

    if (resolvedId > 0 && authToken.trim().isNotEmpty) {
      final Uri profilUri = Uri.parse('$baseUrl/teknisi/$resolvedId/profil');
      if (hasVerifFile || hasPendukungFile) {
        try {
          final request = http.MultipartRequest('POST', profilUri)
            ..headers['Accept'] = 'application/json'
            ..headers['Authorization'] = 'Bearer $authToken'
            ..fields.addAll(fields);
          if (hasVerifFile) {
            request.files.add(
              await http.MultipartFile.fromPath(
                'dokumen_verifikasi',
                trimmedVerifPath,
              ),
            );
          }
          if (hasPendukungFile) {
            request.files.add(
              await http.MultipartFile.fromPath(
                'dokumen_pendukung',
                trimmedPendukungPath,
              ),
            );
          }
          final streamed =
              await request.send().timeout(const Duration(seconds: 8));
          final res = await http.Response.fromStream(streamed);
          final body = _tryDecodeJson(res.body);
          if (res.statusCode >= 200 &&
              res.statusCode < 300 &&
              body['success'] != false) {
            backendUpdated = true;
            backendMessage = (body['message'] ?? '').toString().trim();
          } else {
            await _handleUnauthorizedIfNeeded(res.statusCode, body);
            backendErrorMessage = _extractErrorMessage(
              body,
              'Gagal memperbarui profil (kode ${res.statusCode}).',
            );
            backendErrorStatusCode = res.statusCode;
          }
        } catch (_) {}
      } else {
        try {
          final res = await http
              .patch(
                profilUri,
                headers: _headers(token: authToken),
                body: jsonEncode(fields),
              )
              .timeout(const Duration(seconds: 8));
          final body = _tryDecodeJson(res.body);
          if (res.statusCode >= 200 &&
              res.statusCode < 300 &&
              body['success'] != false) {
            backendUpdated = true;
            backendMessage = (body['message'] ?? '').toString().trim();
          } else {
            await _handleUnauthorizedIfNeeded(res.statusCode, body);
            backendErrorMessage = _extractErrorMessage(
              body,
              'Gagal memperbarui profil (kode ${res.statusCode}).',
            );
            backendErrorStatusCode = res.statusCode;
          }
        } catch (_) {}
      }
    } else if (resolvedId > 0) {
      backendErrorMessage = 'Token autentikasi tidak valid. Silakan login ulang.';
    }

    if (resolvedId > 0 && !backendUpdated) {
      return ApiResponse(
        success: false,
        message: backendErrorMessage ??
            'Tidak dapat menyimpan perubahan profil ke server. Pastikan backend aktif.',
        statusCode: backendErrorStatusCode,
      );
    }

    // Simpan pembaruan ke SharedPreferences agar tetap sinkron secara lokal
    await prefs.setString('nama', cleanNama);
    await prefs.setString('no_telepon', cleanPhone);
    await prefs.setString('domisili_kota', cleanDomisili);
    await prefs.setString('kompetensi', cleanKompetensi);

    if (dokumenVerifikasiName != null &&
        dokumenVerifikasiName.trim().isNotEmpty) {
      await prefs.setString(
        'profile_ktp_name',
        dokumenVerifikasiName.trim(),
      );
      if (resolvedId > 0) {
        await prefs.setString(
          'profile_ktp_name_$resolvedId',
          dokumenVerifikasiName.trim(),
        );
      }
    }
    if (trimmedVerifPath != null && trimmedVerifPath.isNotEmpty) {
      await prefs.setString('profile_ktp_path', trimmedVerifPath);
      if (resolvedId > 0) {
        await prefs.setString('profile_ktp_path_$resolvedId', trimmedVerifPath);
      }
    }
    if (dokumenPendukungName != null &&
        dokumenPendukungName.trim().isNotEmpty) {
      await prefs.setString(
        'profile_cert_name',
        dokumenPendukungName.trim(),
      );
      if (resolvedId > 0) {
        await prefs.setString(
          'profile_cert_name_$resolvedId',
          dokumenPendukungName.trim(),
        );
      }
    }
    if (trimmedPendukungPath != null && trimmedPendukungPath.isNotEmpty) {
      await prefs.setString('profile_cert_path', trimmedPendukungPath);
      if (resolvedId > 0) {
        await prefs.setString(
          'profile_cert_path_$resolvedId',
          trimmedPendukungPath,
        );
      }
    }

    OrderState().updateTechnicianSession(
      id: resolvedId > 0 ? resolvedId : OrderState().technician.id,
      name: cleanNama,
      phone: cleanPhone,
      statusKetersediaan: OrderState().technician.statusKetersediaan,
      domisiliKota: cleanDomisili,
      kompetensi: cleanKompetensi,
    );

    return ApiResponse(
      success: true,
      message: backendMessage.isNotEmpty
          ? backendMessage
          : 'Data dan dokumen profil teknisi berhasil diperbarui.',
      data: {
        'id': resolvedId,
        'nama': cleanNama,
        'no_telepon': cleanPhone,
        'domisili_kota': cleanDomisili,
        'kompetensi': cleanKompetensi,
      },
    );
  }

  /// Mengubah 6 digit PIN keamanan akun teknisi
  static Future<ApiResponse> changeTechnicianPin({
    int? teknisiId,
    required String currentPin,
    required String newPin,
    required String confirmPin,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedId = _resolveStoredUserId(prefs, userId: teknisiId);
    final String authToken = prefs.getString('token') ?? '';
    final String cleanCurrent = currentPin.trim();
    final String cleanNew = newPin.trim();
    final String cleanConfirm = confirmPin.trim();
    final RegExp pinRegex = RegExp(r'^\d{6}$');

    if (!pinRegex.hasMatch(cleanCurrent)) {
      return const ApiResponse(
        success: false,
        message: 'PIN saat ini wajib terdiri dari 6 digit angka.',
      );
    }
    if (!pinRegex.hasMatch(cleanNew)) {
      return const ApiResponse(
        success: false,
        message: 'PIN baru wajib terdiri dari 6 digit angka.',
      );
    }
    if (cleanNew != cleanConfirm) {
      return const ApiResponse(
        success: false,
        message: 'Konfirmasi PIN baru tidak cocok.',
      );
    }
    if (cleanNew == cleanCurrent) {
      return const ApiResponse(
        success: false,
        message: 'PIN baru tidak boleh sama dengan PIN saat ini.',
      );
    }

    if (resolvedId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final Map<String, dynamic> payload = <String, dynamic>{
      'teknisi_id': resolvedId,
      'user_id': resolvedId,
      'pin_lama': cleanCurrent,
      'current_pin': cleanCurrent,
      'old_pin': cleanCurrent,
      'pin_baru': cleanNew,
      'new_pin': cleanNew,
      'pin': cleanNew,
      'pin_baru_confirmation': cleanConfirm,
      'new_pin_confirmation': cleanConfirm,
    };

    try {
      final res = await http
          .patch(
            Uri.parse('$baseUrl/teknisi/$resolvedId/pin'),
            headers: _headers(token: authToken),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      final body = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          body['success'] != false) {
        final String backendMessage = (body['message'] ?? '').toString().trim();
        return ApiResponse(
          success: true,
          message: backendMessage.isNotEmpty
              ? backendMessage
              : 'PIN keamanan akun berhasil diperbarui.',
          statusCode: res.statusCode,
        );
      }
      await _handleUnauthorizedIfNeeded(res.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memperbarui PIN (kode ${res.statusCode}).',
        ),
        data: body,
        statusCode: res.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// POST /orders/{id}/terima
  static Future<ApiResponse> terimaPesanan({
    required int orderId,
    int? teknisiId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedTeknisiId = teknisiId ?? prefs.getInt('id') ?? 0;
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedTeknisiId <= 0) {
      return const ApiResponse(
        success: false,
        message: 'Sesi teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/orders/$orderId/terima');

    try {
      final response = await http
          .post(
            uri,
            headers: _headers(token: authToken),
            body: jsonEncode({
              'teknisi_id': resolvedTeknisiId,
            }),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ?? 'Pesanan berhasil diterima.').toString(),
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal menerima pesanan (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// PATCH /orders/{id}/status
  static Future<ApiResponse> updateOrderStatus({
    required int orderId,
    required String status,
    int? teknisiId,
    double? latitude,
    double? longitude,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedTeknisiId = teknisiId ?? prefs.getInt('id') ?? 0;
    final String authToken = prefs.getString('token') ?? '';
    final double? resolvedLat = latitude ??
        OrderState().technician.latitude ??
        prefs.getDouble('last_latitude');
    final double? resolvedLng = longitude ??
        OrderState().technician.longitude ??
        prefs.getDouble('last_longitude');

    final uri = Uri.parse('$baseUrl/orders/$orderId/status');
    final Map<String, dynamic> payload = <String, dynamic>{
      'status': status,
    };
    if (resolvedTeknisiId > 0) {
      payload['teknisi_id'] = resolvedTeknisiId;
    }
    if (resolvedLat != null && resolvedLng != null) {
      payload['latitude'] = resolvedLat;
      payload['longitude'] = resolvedLng;
    }

    try {
      final response = await http
          .patch(
            uri,
            headers: _headers(token: authToken),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        LocationService.handleOrderStatusChanged(status, orderId: orderId);
        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Status pesanan berhasil diperbarui.').toString(),
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memperbarui status pesanan (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// GET /orders/{id}/temuan
  static Future<ApiResponse> getOrderTemuan({required int orderId}) async {
    final prefs = await SharedPreferences.getInstance();
    final String authToken = prefs.getString('token') ?? '';
    final uri = Uri.parse('$baseUrl/orders/$orderId/temuan');

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final dynamic rawData = body['data'];
        List<dynamic> items = <dynamic>[];
        if (rawData is List) {
          items = rawData;
        } else if (rawData is Map) {
          items = _asList(
            rawData['temuan'] ??
                rawData['temuans'] ??
                rawData['items'] ??
                rawData['data'],
          );
        } else {
          items = _asList(body['temuan'] ?? body['temuans'] ?? body['items']);
        }

        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Daftar temuan berhasil dimuat.').toString(),
          data: {
            'items': items,
            'raw': body,
          },
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat daftar temuan (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// POST /orders/{id}/temuan
  static Future<ApiResponse> createOrderTemuan({
    required int orderId,
    required String deskripsi,
    required num estimasiBiaya,
    int? teknisiId,
    String? fotoBuktiPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedTeknisiId = teknisiId ?? prefs.getInt('id') ?? 0;
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedTeknisiId <= 0) {
      return const ApiResponse(
        success: false,
        message: 'Sesi teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/orders/$orderId/temuan');
    final String trimmedPath = (fotoBuktiPath ?? '').trim();
    final bool hasFile = !kIsWeb &&
        trimmedPath.isNotEmpty &&
        File(trimmedPath).existsSync();

    try {
      final http.Response response;
      if (hasFile) {
        final request = http.MultipartRequest('POST', uri)
          ..headers['Accept'] = 'application/json';
        if (authToken.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $authToken';
        }
        request.fields['teknisi_id'] = resolvedTeknisiId.toString();
        request.fields['deskripsi'] = deskripsi.trim();
        request.fields['estimasi_biaya'] = estimasiBiaya.toString();
        request.files.add(
          await http.MultipartFile.fromPath('foto_bukti', trimmedPath),
        );
        final streamed = await request.send().timeout(_timeout);
        response = await http.Response.fromStream(streamed);
      } else {
        response = await http
            .post(
              uri,
              headers: _headers(token: authToken),
              body: jsonEncode({
                'teknisi_id': resolvedTeknisiId,
                'deskripsi': deskripsi.trim(),
                'estimasi_biaya': estimasiBiaya,
              }),
            )
            .timeout(_timeout);
      }

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ??
                  'Temuan kerusakan tambahan berhasil dicatat.')
              .toString(),
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal mencatat temuan tambahan (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// GET /orders/{id} (dengan fallback dari GET /teknisi/{id}/dashboard)
  static Future<ApiResponse> getOrderDetail({required int orderId}) async {
    final prefs = await SharedPreferences.getInstance();
    final String authToken = prefs.getString('token') ?? '';
    final int resolvedId = _resolveStoredUserId(prefs);
    final double? lastLat =
        OrderState().technician.latitude ?? prefs.getDouble('last_latitude');
    final double? lastLng =
        OrderState().technician.longitude ?? prefs.getDouble('last_longitude');
    final Map<String, String> queryParams = <String, String>{
      if (resolvedId > 0) 'teknisi_id': resolvedId.toString(),
      if (lastLat != null &&
          lastLng != null &&
          !lastLat.isNaN &&
          !lastLng.isNaN &&
          !(lastLat.abs() <= 0.0001 && lastLng.abs() <= 0.0001)) ...{
        'latitude': lastLat.toString(),
        'longitude': lastLng.toString(),
      },
    };
    final Uri uri = Uri.parse('$baseUrl/orders/$orderId').replace(
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(const Duration(seconds: 10));

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final Map<String, dynamic> dataMap = _asMap(body['data']) ??
            _asMap(body['order']) ??
            body;
        final Map<String, dynamic> orderMap =
            _asMap(dataMap['order']) ?? dataMap;
        if (orderMap.containsKey('id') ||
            orderMap.containsKey('biaya_utama') ||
            orderMap.containsKey('biaya_final')) {
          return ApiResponse(
            success: true,
            message:
                (body['message'] ?? 'Detail pesanan berhasil dimuat.').toString(),
            data: orderMap,
            statusCode: response.statusCode,
          );
        }
      } else {
        if (await _handleUnauthorizedIfNeeded(response.statusCode, body)) {
          return ApiResponse(
            success: false,
            message: _extractErrorMessage(
              body,
              'Sesi Anda telah berakhir. Silakan login ulang.',
            ),
            data: body,
            statusCode: response.statusCode,
          );
        }
      }
    } catch (_) {}

    final dashboardResult = await getDashboard();
    if (dashboardResult.success && dashboardResult.data != null) {
      final List<dynamic> allOrders = <dynamic>[
        ..._asList(dashboardResult.data!['pesanan_aktif']),
        ..._asList(dashboardResult.data!['riwayat_pesanan']),
        ..._asList(dashboardResult.data!['pesanan_tersedia']),
      ];
      for (final raw in allOrders) {
        final map = _asMap(raw);
        if (map != null &&
            _toInt(map['id'] ?? map['order_id']) == orderId) {
          return ApiResponse(
            success: true,
            message: 'Detail pesanan dimuat.',
            data: map,
          );
        }
      }
    }

    return const ApiResponse(
      success: false,
      message: 'Detail pesanan tidak ditemukan.',
    );
  }

  /// POST /orders/{id}/bayar (mendukung JSON atau multipart dengan bukti_pembayaran)
  static Future<ApiResponse> konfirmasiPembayaranTunai({
    required int orderId,
    int? teknisiId,
    String metode = 'tunai',
    String? buktiPembayaranPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedTeknisiId = teknisiId ?? prefs.getInt('id') ?? 0;
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedTeknisiId <= 0) {
      return const ApiResponse(
        success: false,
        message: 'Sesi teknisi tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/orders/$orderId/bayar');
    final String trimmedPath = (buktiPembayaranPath ?? '').trim();

    try {
      final http.Response response;
      if (trimmedPath.isNotEmpty) {
        final request = http.MultipartRequest('POST', uri);
        request.headers['Accept'] = 'application/json';
        if (authToken.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $authToken';
        }
        request.fields['metode'] = metode;
        request.fields['metode_pembayaran'] = metode;
        request.fields['dikonfirmasi_oleh'] = resolvedTeknisiId.toString();
        request.fields['teknisi_id'] = resolvedTeknisiId.toString();
        request.files.add(
          await http.MultipartFile.fromPath('bukti_pembayaran', trimmedPath),
        );
        final streamed = await request.send().timeout(_timeout);
        response = await http.Response.fromStream(streamed);
      } else {
        response = await http
            .post(
              uri,
              headers: _headers(token: authToken),
              body: jsonEncode({
                'metode': metode,
                'metode_pembayaran': metode,
                'dikonfirmasi_oleh': resolvedTeknisiId,
                'teknisi_id': resolvedTeknisiId,
              }),
            )
            .timeout(_timeout);
      }

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        return ApiResponse(
          success: true,
          message: (body['message'] ??
                  'Pembayaran tunai berhasil dikonfirmasi.')
              .toString(),
          data: _asMap(body['data']) ?? body,
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      final String fallbackMessage = response.statusCode == 422
          ? 'Data pembayaran belum valid atau belum lengkap. Periksa kembali metode dan bukti pembayaran.'
          : 'Gagal mengonfirmasi pembayaran (kode ${response.statusCode}).';
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          fallbackMessage,
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// Cache in-memory tambahan agar status notifikasi yang sudah dilihat/dibaca
  /// langsung sinkron tanpa jeda I/O dan tetap persisten di SharedPreferences lintas login.
  static final Set<String> _memoryReadNotificationKeys = <String>{};

  static String _normalizeNotifKeyPart(String input) {
    return input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static int _resolveStoredUserId(SharedPreferences prefs, {int? userId}) {
    if (userId != null && userId > 0) return userId;
    final int fromUserId = _toInt(prefs.get('user_id'));
    if (fromUserId > 0) return fromUserId;
    final int fromId = _toInt(prefs.get('id'));
    if (fromId > 0) return fromId;
    final int fromState = OrderState().technician.id;
    if (fromState > 0) return fromState;
    return 0;
  }

  /// GET /notifications?role=...&user_id=...
  static Future<ApiResponse> getNotifications({
    int? userId,
    String? role,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedUserId = _resolveStoredUserId(prefs, userId: userId);
    final String resolvedRole =
        (role ?? prefs.getString('role') ?? 'teknisi').trim();
    final String authToken = prefs.getString('token') ?? '';

    if (resolvedUserId <= 0) {
      return const ApiResponse(
        success: false,
        message: 'Sesi pengguna tidak ditemukan. Silakan login ulang.',
      );
    }

    final uri = Uri.parse('$baseUrl/notifications').replace(
      queryParameters: {
        'role': resolvedRole.isNotEmpty ? resolvedRole : 'teknisi',
        'user_id': resolvedUserId.toString(),
      },
    );

    try {
      final response = await http
          .get(uri, headers: _headers(token: authToken))
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final dynamic rawData = body['data'];
        List<dynamic> items = <dynamic>[];
        if (rawData is List) {
          items = rawData;
        } else if (rawData is Map) {
          items = _asList(
            rawData['notifications'] ??
                rawData['notifikasi'] ??
                rawData['items'] ??
                rawData['data'],
          );
        } else {
          items = _asList(
            body['notifications'] ?? body['notifikasi'] ?? body['items'],
          );
        }

        final Set<String> localReadKeys =
            await getReadNotificationKeys(userId: resolvedUserId);

        final List<Map<String, dynamic>> normalizedItems =
            <Map<String, dynamic>>[];
        int unreadCount = 0;

        for (int i = 0; i < items.length; i++) {
          final map = _asMap(items[i]);
          if (map == null) continue;
          final Map<String, dynamic> copy = Map<String, dynamic>.from(map);
          final NotificationModel parsedModel =
              NotificationModel.fromJson(copy);
          final List<String> candidateKeys =
              buildNotificationKeysForModel(parsedModel, index: i);

          final bool isBackendRead = parsedModel.isRead ||
              copy['is_read'] == true ||
              copy['is_read'] == 1 ||
              copy['dibaca'] == true ||
              copy['dibaca'] == 1 ||
              copy['read_at'] != null;
          final bool isLocalRead =
              candidateKeys.any((k) => localReadKeys.contains(k));
          final bool resolvedRead = isBackendRead || isLocalRead;

          copy['is_read'] = resolvedRead;
          copy['dibaca'] = resolvedRead ? 1 : 0;
          if (!resolvedRead) {
            unreadCount++;
          }
          normalizedItems.add(copy);
        }

        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Notifikasi berhasil dimuat.').toString(),
          data: {
            'items': normalizedItems,
            'count': normalizedItems.length,
            'unread_count': unreadCount,
          },
          statusCode: response.statusCode,
        );
      }

      await _handleUnauthorizedIfNeeded(response.statusCode, body);
      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat notifikasi (kode ${response.statusCode}).',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi ke server melebihi batas waktu. Coba lagi.',
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Pastikan backend aktif.',
        data: {'error': e.toString()},
      );
    }
  }

  /// Membuat kunci unik notifikasi untuk penyimpanan status sudah dibaca/dilihat
  static String buildNotificationStorageKey({
    int? id,
    int? orderId,
    String judul = '',
    String waktu = '',
  }) {
    if (id != null && id > 0) {
      return 'id_$id';
    }
    return 'sig_${orderId ?? 0}_${judul.trim()}_${waktu.trim()}';
  }

  /// Menghasilkan seluruh variasi kunci deterministik untuk sebuah NotificationModel
  /// agar tetap cocok 100% meskipun teknisi logout dan login ulang (termasuk jika
  /// string waktu relatif berubah atau id dinamis).
  static List<String> buildNotificationKeysForModel(
    NotificationModel item, {
    int? index,
  }) {
    final String normJudul = _normalizeNotifKeyPart(item.judul);
    final String normPesan = _normalizeNotifKeyPart(item.pesan);
    final String normTipe = _normalizeNotifKeyPart(item.tipe);
    final int ordId = item.orderId ?? 0;

    final List<String> keys = <String>[
      'sig_${ordId}_${item.judul.trim()}_${item.waktu.trim()}',
      'content_${ordId}_${item.judul.trim()}_${item.pesan.trim()}',
      'norm_content_${ordId}_${normJudul}_$normPesan',
      'text_${normJudul}_$normPesan',
    ];
    if (item.id > 0) {
      keys.insert(0, 'id_${item.id}');
    }
    if (item.rawId.isNotEmpty) {
      keys.add('raw_id_${_normalizeNotifKeyPart(item.rawId)}');
    }
    if (item.createdAt.isNotEmpty) {
      keys.add(
        'created_${ordId}_${normJudul}_${_normalizeNotifKeyPart(item.createdAt)}',
      );
    }
    if (ordId > 0) {
      keys.add('order_${ordId}_$normJudul');
      if (normTipe.isNotEmpty) {
        keys.add('order_tipe_${ordId}_$normTipe');
      }
    }
    if (index != null && index >= 0) {
      keys.add('idx_${index}_${ordId}_$normJudul');
    }
    return keys;
  }

  /// Mengambil daftar kunci notifikasi yang sudah dibaca/dilihat oleh teknisi
  /// (Tetap tersimpan meskipun teknisi logout dan login ulang)
  static Future<Set<String>> getReadNotificationKeys({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedUserId = _resolveStoredUserId(prefs, userId: userId);
    String rawPhone = prefs.getString('no_telepon') ?? '';
    if (rawPhone.trim().isEmpty) {
      rawPhone = OrderState().technician.phone;
    }
    final String phone = normalizePhone(rawPhone);

    final Set<String> combined = <String>{};
    if (resolvedUserId > 0) {
      combined.addAll(
        prefs.getStringList('read_notif_keys_$resolvedUserId') ?? <String>[],
      );
    }
    if (phone.isNotEmpty) {
      combined.addAll(
        prefs.getStringList('read_notif_keys_phone_$phone') ?? <String>[],
      );
    }
    combined.addAll(
      prefs.getStringList('read_notif_keys_global') ?? <String>[],
    );

    // Gabungkan seluruh bucket read_notif_keys_* yang ada di SharedPreferences
    for (final String key in prefs.getKeys()) {
      if (key.startsWith('read_notif_keys_')) {
        final List<String>? list = prefs.getStringList(key);
        if (list != null) {
          combined.addAll(list);
        }
      }
    }

    if (combined.isEmpty) {
      _memoryReadNotificationKeys.clear();
    } else {
      _memoryReadNotificationKeys.addAll(combined);
      combined.addAll(_memoryReadNotificationKeys);
    }

    return combined;
  }

  static Future<void> _saveReadKeysToPrefs({
    required SharedPreferences prefs,
    required int resolvedUserId,
    required Iterable<String> newKeys,
  }) async {
    final List<String> validKeys =
        newKeys.map((k) => k.trim()).where((k) => k.isNotEmpty).toList();
    if (validKeys.isEmpty) return;

    _memoryReadNotificationKeys.addAll(validKeys);

    if (resolvedUserId > 0) {
      final String userPrefKey = 'read_notif_keys_$resolvedUserId';
      final Set<String> userSet =
          (prefs.getStringList(userPrefKey) ?? <String>[]).toSet()
            ..addAll(validKeys);
      await prefs.setStringList(userPrefKey, userSet.toList());
    }

    String rawPhone = prefs.getString('no_telepon') ?? '';
    if (rawPhone.trim().isEmpty) {
      rawPhone = OrderState().technician.phone;
    }
    final String phone = normalizePhone(rawPhone);
    if (phone.isNotEmpty) {
      final String phonePrefKey = 'read_notif_keys_phone_$phone';
      final Set<String> phoneSet =
          (prefs.getStringList(phonePrefKey) ?? <String>[]).toSet()
            ..addAll(validKeys);
      await prefs.setStringList(phonePrefKey, phoneSet.toList());
    }

    const String globalPrefKey = 'read_notif_keys_global';
    final Set<String> globalSet =
        (prefs.getStringList(globalPrefKey) ?? <String>[]).toSet()
          ..addAll(validKeys);
    await prefs.setStringList(globalPrefKey, globalSet.toList());
  }

  /// Menandai 1 notifikasi sebagai sudah dibaca/dilihat (persisten lintas login ulang + sinkronisasi API)
  static Future<void> markNotificationAsRead({
    int? notificationId,
    int? orderId,
    String judul = '',
    String pesan = '',
    String waktu = '',
    String? customKey,
    int? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedUserId = _resolveStoredUserId(prefs, userId: userId);
    final String authToken = prefs.getString('token') ?? '';
    final String normJudul = _normalizeNotifKeyPart(judul);
    final String normPesan = _normalizeNotifKeyPart(pesan);
    final int ordId = orderId ?? 0;

    final Set<String> keysToSave = <String>{
      buildNotificationStorageKey(
        id: notificationId,
        orderId: orderId,
        judul: judul,
        waktu: waktu,
      ),
      'sig_${ordId}_${judul.trim()}_${waktu.trim()}',
      'content_${ordId}_${judul.trim()}_${pesan.trim()}',
      'norm_content_${ordId}_${normJudul}_$normPesan',
      'text_${normJudul}_$normPesan',
    };
    if (notificationId != null && notificationId > 0) {
      keysToSave.add('id_$notificationId');
      keysToSave.add('raw_id_$notificationId');
    }
    if (ordId > 0) {
      keysToSave.add('order_${ordId}_$normJudul');
    }
    if (customKey != null && customKey.trim().isNotEmpty) {
      keysToSave.add(customKey.trim());
    }

    await _saveReadKeysToPrefs(
      prefs: prefs,
      resolvedUserId: resolvedUserId,
      newKeys: keysToSave,
    );

    // Best-effort sync ke backend bila endpoint tersedia
    if (notificationId != null && notificationId > 0) {
      final List<Uri> readEndpoints = <Uri>[
        Uri.parse('$baseUrl/notifications/$notificationId/read'),
        Uri.parse('$baseUrl/notifications/$notificationId/dibaca'),
      ];
      for (final uri in readEndpoints) {
        try {
          final res = await http
              .patch(
                uri,
                headers: _headers(token: authToken),
                body: jsonEncode({
                  'is_read': true,
                  'dibaca': 1,
                  'user_id': resolvedUserId,
                }),
              )
              .timeout(const Duration(seconds: 4));
          if (res.statusCode >= 200 && res.statusCode < 300) {
            break;
          }
          await _handleUnauthorizedIfNeeded(
            res.statusCode,
            _tryDecodeJson(res.body),
          );
        } catch (_) {}
      }
    }
  }

  /// Menandai seluruh notifikasi sebagai sudah dibaca/dilihat
  static Future<void> markAllNotificationsAsRead({
    required List<String> keys,
    List<int> notificationIds = const <int>[],
    int? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedUserId = _resolveStoredUserId(prefs, userId: userId);
    final String authToken = prefs.getString('token') ?? '';

    final Set<String> keysToSave = <String>{...keys};
    for (final id in notificationIds) {
      if (id > 0) {
        keysToSave.add('id_$id');
        keysToSave.add('raw_id_$id');
      }
    }

    await _saveReadKeysToPrefs(
      prefs: prefs,
      resolvedUserId: resolvedUserId,
      newKeys: keysToSave,
    );

    // Best-effort sync ke backend bila endpoint tersedia
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/notifications/read-all'),
            headers: _headers(token: authToken),
            body: jsonEncode({
              'role': 'teknisi',
              'user_id': resolvedUserId,
            }),
          )
          .timeout(const Duration(seconds: 4));
      await _handleUnauthorizedIfNeeded(
        res.statusCode,
        _tryDecodeJson(res.body),
      );
    } catch (_) {}
  }

  /// Mengecek apakah sesi masuk teknisi (`token` serta `id` / `user_id`) sudah ada, tidak kosong, dan bukan status menunggu/ditolak/nonaktif
  static Future<bool> hasActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final String token = (prefs.getString('token') ?? '').trim();
    final dynamic rawId = prefs.get('id') ?? prefs.get('user_id');
    final int id = _toInt(rawId);
    final String idStr = (rawId?.toString() ?? '').trim();
    final String verif =
        (prefs.getString('status_verifikasi') ?? 'disetujui').trim().toLowerCase();
    final String avail =
        (prefs.getString('status_ketersediaan') ?? 'offline').trim().toLowerCase();
    if (verif == 'menunggu' || verif == 'ditolak' || isDeactivatedAvailability(avail)) {
      return false;
    }
    return token.isNotEmpty && (id > 0 || (idStr.isNotEmpty && idStr != '0'));
  }

  /// Ambil data sesi teknisi tersimpan di SharedPreferences
  static Future<Map<String, dynamic>?> getSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    final String token = (prefs.getString('token') ?? '').trim();
    final dynamic rawId = prefs.get('id') ?? prefs.get('user_id');
    final int id = _toInt(rawId);
    final String? nama = prefs.getString('nama');
    if (token.isEmpty || id <= 0) return null;

    return {
      'token': token,
      'id': id,
      'nama': nama ?? 'Teknisi',
      'no_telepon': prefs.getString('no_telepon') ?? '',
      'status_verifikasi':
          prefs.getString('status_verifikasi') ?? 'disetujui',
      'status_ketersediaan': prefs.getString('status_ketersediaan') ?? 'offline',
      'domisili_kota': prefs.getString('domisili_kota') ?? '',
      'kompetensi': prefs.getString('kompetensi') ?? '',
      'rating_rata': prefs.getDouble('rating_rata') ?? 0.0,
      'last_latitude': prefs.getDouble('last_latitude'),
      'last_longitude': prefs.getDouble('last_longitude'),
    };
  }

  /// Mengirim posisi koordinat terbaru teknisi ke backend Laravel agar
  /// tabel `teknisi` (`lat_terakhir`, `lng_terakhir`) dan `tracking_log` ikut terbarui.
  static Future<ApiResponse> updateTechnicianLocation({
    required double latitude,
    required double longitude,
    int? teknisiId,
    int? orderId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int resolvedTeknisiId = teknisiId ?? prefs.getInt('id') ?? 0;
    final String authToken = prefs.getString('token') ?? '';
    final String currentStatus =
        prefs.getString('status_ketersediaan') ?? 'online';

    await prefs.setDouble('last_latitude', latitude);
    await prefs.setDouble('last_longitude', longitude);

    if (resolvedTeknisiId <= 0 || authToken.trim().isEmpty) {
      return const ApiResponse(
        success: false,
        message: 'Sesi atau token teknisi tidak ditemukan.',
      );
    }

    final Map<String, dynamic> payload = <String, dynamic>{
      'status_ketersediaan': currentStatus,
      'latitude': latitude,
      'longitude': longitude,
    };

    bool updatedAny = false;
    try {
      final res = await http
          .patch(
            Uri.parse('$baseUrl/teknisi/$resolvedTeknisiId/status'),
            headers: _headers(token: authToken),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        updatedAny = true;
      } else {
        await _handleUnauthorizedIfNeeded(
          res.statusCode,
          _tryDecodeJson(res.body),
        );
      }
    } catch (_) {}

    return ApiResponse(
      success: updatedAny,
      message: updatedAny
          ? 'Lokasi GPS teknisi berhasil diperbarui.'
          : 'Koordinat disimpan secara lokal.',
      data: {
        'latitude': latitude,
        'longitude': longitude,
      },
    );
  }

  /// GET /settings/qris untuk mengambil URL gambar QRIS dinamis dan timestamp updated_at
  static Future<ApiResponse> getQrisSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final String authToken = prefs.getString('token') ?? '';
    final Uri uri = Uri.parse('$baseUrl/settings/qris');

    try {
      final response = await http
          .get(
            uri,
            headers: _headers(token: authToken.isNotEmpty ? authToken : null),
          )
          .timeout(_timeout);

      final body = _tryDecodeJson(response.body);
      final bool isSuccess = body['success'] == true ||
          (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              body['success'] != false);

      if (isSuccess) {
        final Map<String, dynamic> dataMap = _asMap(body['data']) ?? body;
        return ApiResponse(
          success: true,
          message:
              (body['message'] ?? 'Pengaturan QRIS berhasil dimuat.').toString(),
          data: dataMap,
          statusCode: response.statusCode,
        );
      }

      if (await _handleUnauthorizedIfNeeded(response.statusCode, body)) {
        return ApiResponse(
          success: false,
          message: _extractErrorMessage(
            body,
            'Sesi Anda telah berakhir. Silakan login ulang.',
          ),
          data: body,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        success: false,
        message: _extractErrorMessage(
          body,
          'Gagal memuat pengaturan QRIS.',
        ),
        data: body,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const ApiResponse(
        success: false,
        message: 'Koneksi timeout saat memuat QRIS.',
      );
    } on SocketException {
      return const ApiResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server.',
      );
    } catch (_) {
      return const ApiResponse(
        success: false,
        message: 'Terjadi kesalahan saat memuat QRIS.',
      );
    }
  }

  /// POST /auth/logout untuk mencabut token di server, lalu selalu membersihkan sesi lokal
  static Future<void> logout({int? teknisiId}) async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final String authToken = (prefs.getString('token') ?? '').trim();

      if (teknisiId != null && teknisiId > 0 && authToken.isNotEmpty) {
        try {
          await http
              .patch(
                Uri.parse('$baseUrl/teknisi/$teknisiId/status'),
                headers: _headers(token: authToken),
                body: jsonEncode({'status_ketersediaan': 'offline'}),
              )
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // Abaikan error status offline saat logout
        }
      }

      if (authToken.isNotEmpty) {
        await http
            .post(
              Uri.parse('$baseUrl/auth/logout'),
              headers: _headers(token: authToken),
            )
            .timeout(_timeout);
      }
    } catch (_) {
      // Tetap lanjutkan pembersihan sesi lokal meskipun request gagal/timeout
    } finally {
      try {
        await clearSession();
      } finally {
        OrderState().clearTechnicianSession();
        _isLoggingOut = false;
      }
    }
  }

  /// Hapus data sesi saat logout
  static Future<void> clearSession() async {
    LocationService.stopTracking();
    await LocationService.resetLastSentCoordinates();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('id');
    await prefs.remove('user_id');
    await prefs.remove('role');
    await prefs.remove('nama');
    await prefs.remove('no_telepon');
    await prefs.remove('status_verifikasi');
    await prefs.remove('status_ketersediaan');
    await prefs.remove('domisili_kota');
    await prefs.remove('kompetensi');
    await prefs.remove('rating_rata');
    await prefs.remove('last_latitude');
    await prefs.remove('last_longitude');
    await prefs.remove('saved_pin');
    for (final String key in prefs.getKeys().toList()) {
      if (key.startsWith('saved_pin_') || key.startsWith('profile_override_')) {
        await prefs.remove(key);
      }
    }
  }
}
