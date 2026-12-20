import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TechnicianRegistrationData {
  int? teknisiId;
  bool isResubmission;
  String rejectionNote;
  String fullName;
  String phone;
  String email;
  String pin;
  String domisiliKota;
  double? latitude;
  double? longitude;
  List<String> skills;
  String experience;
  List<String> tools;
  String otp;
  String otpVerifiedToken;
  String otpVerifiedEmail;
  DateTime? otpCooldownUntil;
  DateTime? otpExpiresAt;
  bool isOtpLocked;
  int? otpAttemptsRemaining;
  String? selfieFilePath;
  String selfieFileName;
  String selfieFileSize;
  String? ktpFilePath;
  String ktpFileName;
  String ktpFileSize;
  String? certificateFilePath;
  String certificateFileName;
  String certificateFileSize;
  String partnerId;

  TechnicianRegistrationData({
    this.teknisiId,
    this.isResubmission = false,
    this.rejectionNote = '',
    this.fullName = '',
    this.phone = '',
    this.email = '',
    this.pin = '',
    this.domisiliKota = '',
    this.latitude,
    this.longitude,
    List<String>? skills,
    this.experience = '',
    List<String>? tools,
    this.otp = '',
    this.otpVerifiedToken = '',
    this.otpVerifiedEmail = '',
    this.otpCooldownUntil,
    this.otpExpiresAt,
    this.isOtpLocked = false,
    this.otpAttemptsRemaining,
    this.selfieFilePath,
    this.selfieFileName = '',
    this.selfieFileSize = '',
    this.ktpFilePath,
    this.ktpFileName = '',
    this.ktpFileSize = '',
    this.certificateFilePath,
    this.certificateFileName = '',
    this.certificateFileSize = '',
    this.partnerId = '',
  })  : skills = skills ?? <String>[],
        tools = tools ?? <String>[];

  bool get isEmailOtpVerified {
    final String cleanEmail = email.trim().toLowerCase();
    return otpVerifiedToken.trim().isNotEmpty &&
        cleanEmail.isNotEmpty &&
        otpVerifiedEmail.trim().toLowerCase() == cleanEmail;
  }

  String buildKompetensiSummary() {
    final List<String> parts = <String>[];
    if (skills.isNotEmpty) {
      parts.add('Keahlian: ${skills.join(', ')}');
    }
    if (experience.trim().isNotEmpty) {
      parts.add('Pengalaman: ${experience.trim()}');
    }
    if (tools.isNotEmpty) {
      parts.add('Alat Mandiri: ${tools.join(', ')}');
    }
    return parts.join(' | ');
  }
}

class TechnicianState extends ChangeNotifier {
  static final TechnicianState _instance = TechnicianState._internal();
  factory TechnicianState() => _instance;
  TechnicianState._internal();

  TechnicianRegistrationData data = TechnicianRegistrationData();

  static const String _prefKeyEmail = 'reg_draft_email';
  static const String _prefKeyFullName = 'reg_draft_full_name';
  static const String _prefKeyPhone = 'reg_draft_phone';
  static const String _prefKeyDomisili = 'reg_draft_domisili';
  static const String _prefKeyOtp = 'reg_draft_otp';
  static const String _prefKeyOtpCooldownUntil = 'reg_draft_otp_cooldown_until';
  static const String _prefKeyOtpExpiresAt = 'reg_draft_otp_expires_at';
  static const String _prefKeyOtpVerifiedToken = 'reg_draft_otp_verified_token';
  static const String _prefKeyOtpVerifiedEmail = 'reg_draft_otp_verified_email';
  static const String _prefKeyOtpVerifiedUntil = 'reg_draft_otp_verified_until';

  void updateName(String name) {
    data.fullName = name;
    notifyListeners();
  }

  void updatePhone(String phone) {
    data.phone = phone;
    notifyListeners();
  }

  void updateEmail(String email) {
    final String normalized = email.trim().toLowerCase();
    final String prev = data.email.trim().toLowerCase();
    data.email = normalized;
    if (normalized != prev) {
      data.otp = '';
      data.otpVerifiedToken = '';
      data.otpVerifiedEmail = '';
      data.otpCooldownUntil = null;
      data.otpExpiresAt = null;
      data.isOtpLocked = false;
      data.otpAttemptsRemaining = null;
    }
    notifyListeners();
  }

  void updatePin(String pin) {
    data.pin = pin;
    notifyListeners();
  }

  void updateDomisiliKota(String domisiliKota) {
    data.domisiliKota = domisiliKota;
    notifyListeners();
  }

  void updateCoordinates({double? latitude, double? longitude}) {
    data.latitude = latitude;
    data.longitude = longitude;
    notifyListeners();
  }

  void toggleSkill(String skill) {
    if (data.skills.contains(skill)) {
      data.skills.remove(skill);
    } else {
      data.skills.add(skill);
    }
    notifyListeners();
  }

  void setExperience(String exp) {
    data.experience = exp;
    notifyListeners();
  }

  void toggleTool(String tool) {
    if (data.tools.contains(tool)) {
      data.tools.remove(tool);
    } else {
      data.tools.add(tool);
    }
    notifyListeners();
  }

  void updateOtp(String otp) {
    data.otp = otp;
    notifyListeners();
  }

  void setOtpSentMetadata({
    required String email,
    int cooldownSeconds = 60,
    int ttlSeconds = 300,
    bool isLocked = false,
    int? attemptsRemaining,
  }) {
    final DateTime now = DateTime.now();
    data.email = email.trim().toLowerCase();
    data.otpCooldownUntil =
        cooldownSeconds > 0 ? now.add(Duration(seconds: cooldownSeconds)) : null;
    data.otpExpiresAt =
        ttlSeconds > 0 ? now.add(Duration(seconds: ttlSeconds)) : null;
    data.isOtpLocked = isLocked && cooldownSeconds > 0;
    if (attemptsRemaining != null) {
      data.otpAttemptsRemaining = attemptsRemaining;
    }
    notifyListeners();
    saveDraftToPrefs();
  }

  void setOtpVerified({
    required String email,
    required String token,
  }) {
    final String normalized = email.trim().toLowerCase();
    data.email = normalized;
    data.otpVerifiedEmail = normalized;
    data.otpVerifiedToken = token.trim();
    data.isOtpLocked = false;
    data.otpAttemptsRemaining = null;
    notifyListeners();
    saveDraftToPrefs();
  }

  int remainingCooldownSeconds() {
    final DateTime? until = data.otpCooldownUntil;
    if (until == null) return 0;
    final int diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Future<void> _prefsQueue = Future<void>.value();

  Future<T> _enqueuePrefs<T>(Future<T> Function() action) {
    final completer = _prefsQueue.then((_) => action(), onError: (_) => action());
    _prefsQueue = completer.then((_) {}, onError: (_) {});
    return completer;
  }

  Future<void> saveDraftToPrefs() {
    return _enqueuePrefs(() async {
      try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyEmail, data.email.trim());
      await prefs.setString(_prefKeyFullName, data.fullName.trim());
      await prefs.setString(_prefKeyPhone, data.phone.trim());
      await prefs.setString(_prefKeyDomisili, data.domisiliKota.trim());
      await prefs.setString(_prefKeyOtp, data.otp.trim());

      if (data.otpCooldownUntil != null) {
        await prefs.setInt(
          _prefKeyOtpCooldownUntil,
          data.otpCooldownUntil!.millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove(_prefKeyOtpCooldownUntil);
      }

      if (data.otpExpiresAt != null) {
        await prefs.setInt(
          _prefKeyOtpExpiresAt,
          data.otpExpiresAt!.millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove(_prefKeyOtpExpiresAt);
      }

      if (data.isEmailOtpVerified) {
        await prefs.setString(_prefKeyOtpVerifiedToken, data.otpVerifiedToken);
        await prefs.setString(_prefKeyOtpVerifiedEmail, data.otpVerifiedEmail);
        await prefs.setInt(
          _prefKeyOtpVerifiedUntil,
          DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove(_prefKeyOtpVerifiedToken);
        await prefs.remove(_prefKeyOtpVerifiedEmail);
        await prefs.remove(_prefKeyOtpVerifiedUntil);
      }
    } catch (_) {}
    });
  }

  Future<void> restoreDraftFromPrefs() {
    return _enqueuePrefs(() async {
      try {
      final prefs = await SharedPreferences.getInstance();
      final String savedEmail = (prefs.getString(_prefKeyEmail) ?? '').trim();
      if (data.email.trim().isEmpty && savedEmail.isNotEmpty) {
        data.email = savedEmail;
      }
      final String savedName = (prefs.getString(_prefKeyFullName) ?? '').trim();
      if (data.fullName.trim().isEmpty && savedName.isNotEmpty) {
        data.fullName = savedName;
      }
      final String savedPhone = (prefs.getString(_prefKeyPhone) ?? '').trim();
      if (data.phone.trim().isEmpty && savedPhone.isNotEmpty) {
        data.phone = savedPhone;
      }
      final String savedDomisili =
          (prefs.getString(_prefKeyDomisili) ?? '').trim();
      if (data.domisiliKota.trim().isEmpty && savedDomisili.isNotEmpty) {
        data.domisiliKota = savedDomisili;
      }
      final String savedOtp = (prefs.getString(_prefKeyOtp) ?? '').trim();
      if (data.otp.trim().isEmpty && savedOtp.isNotEmpty) {
        data.otp = savedOtp;
      }

      final int? cooldownMs = prefs.getInt(_prefKeyOtpCooldownUntil);
      if (cooldownMs != null && cooldownMs > DateTime.now().millisecondsSinceEpoch) {
        data.otpCooldownUntil = DateTime.fromMillisecondsSinceEpoch(cooldownMs);
      }

      final int? expiresMs = prefs.getInt(_prefKeyOtpExpiresAt);
      if (expiresMs != null && expiresMs > DateTime.now().millisecondsSinceEpoch) {
        data.otpExpiresAt = DateTime.fromMillisecondsSinceEpoch(expiresMs);
      }

      final String verifiedToken =
          (prefs.getString(_prefKeyOtpVerifiedToken) ?? '').trim();
      final String verifiedEmail =
          (prefs.getString(_prefKeyOtpVerifiedEmail) ?? '').trim().toLowerCase();
      final int verifiedUntilMs = prefs.getInt(_prefKeyOtpVerifiedUntil) ?? 0;
      if (verifiedToken.isNotEmpty &&
          verifiedEmail.isNotEmpty &&
          verifiedEmail == data.email.trim().toLowerCase() &&
          verifiedUntilMs > DateTime.now().millisecondsSinceEpoch) {
        data.otpVerifiedToken = verifiedToken;
        data.otpVerifiedEmail = verifiedEmail;
      }
      notifyListeners();
    } catch (_) {}
    });
  }

  Future<void> clearDraftFromPrefs() {
    return _enqueuePrefs(() async {
      try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyEmail);
      await prefs.remove(_prefKeyFullName);
      await prefs.remove(_prefKeyPhone);
      await prefs.remove(_prefKeyDomisili);
      await prefs.remove(_prefKeyOtp);
      await prefs.remove(_prefKeyOtpCooldownUntil);
      await prefs.remove(_prefKeyOtpExpiresAt);
      await prefs.remove(_prefKeyOtpVerifiedToken);
      await prefs.remove(_prefKeyOtpVerifiedEmail);
      await prefs.remove(_prefKeyOtpVerifiedUntil);
    } catch (_) {}
    });
  }

  void updateSelfieFile({
    required String path,
    required String name,
    String size = '',
  }) {
    data.selfieFilePath = path;
    data.selfieFileName = name;
    data.selfieFileSize = size;
    notifyListeners();
  }

  void clearSelfieFile() {
    data.selfieFilePath = null;
    data.selfieFileName = '';
    data.selfieFileSize = '';
    notifyListeners();
  }

  void updateKtpFile({
    required String path,
    required String name,
    String size = '',
  }) {
    data.ktpFilePath = path;
    data.ktpFileName = name;
    data.ktpFileSize = size;
    notifyListeners();
  }

  void clearKtpFile() {
    data.ktpFilePath = null;
    data.ktpFileName = '';
    data.ktpFileSize = '';
    notifyListeners();
  }

  void updateCertificateFile({
    required String path,
    required String name,
    String size = '',
  }) {
    data.certificateFilePath = path;
    data.certificateFileName = name;
    data.certificateFileSize = size;
    notifyListeners();
  }

  void clearCertificateFile() {
    data.certificateFilePath = null;
    data.certificateFileName = '';
    data.certificateFileSize = '';
    notifyListeners();
  }

  void updatePartnerId(String partnerId) {
    data.partnerId = partnerId;
    notifyListeners();
  }

  /// Mengisi data awal form registrasi untuk perbaikan & pengajuan ulang
  /// saat verifikasi akun teknisi berstatus `ditolak`.
  void prefillForResubmission({
    int? teknisiId,
    String fullName = '',
    String phone = '',
    String email = '',
    String pin = '',
    String domisiliKota = '',
    String kompetensi = '',
    String rejectionNote = '',
  }) {
    final List<String> parsedSkills = <String>[];
    String parsedExperience = '';
    final List<String> parsedTools = <String>[];

    final String trimmedKomp = kompetensi.trim();
    if (trimmedKomp.isNotEmpty) {
      if (trimmedKomp.contains('|') ||
          trimmedKomp.toLowerCase().contains('keahlian:')) {
        final segments = trimmedKomp.split('|');
        for (final seg in segments) {
          final String s = seg.trim();
          final String lower = s.toLowerCase();
          if (lower.startsWith('keahlian:')) {
            final String val = s.substring('keahlian:'.length).trim();
            parsedSkills.addAll(
              val
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty),
            );
          } else if (lower.startsWith('pengalaman:')) {
            parsedExperience = s.substring('pengalaman:'.length).trim();
          } else if (lower.startsWith('alat mandiri:')) {
            final String val = s.substring('alat mandiri:'.length).trim();
            parsedTools.addAll(
              val
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty),
            );
          }
        }
      } else {
        parsedSkills.addAll(
          trimmedKomp
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty),
        );
      }
    }

    String cleanPhone = phone.trim();
    if (cleanPhone.startsWith('+62')) {
      cleanPhone = '0${cleanPhone.substring(3).trim()}';
    } else if (cleanPhone.startsWith('62')) {
      cleanPhone = '0${cleanPhone.substring(2).trim()}';
    }

    data = TechnicianRegistrationData(
      teknisiId: (teknisiId != null && teknisiId > 0) ? teknisiId : null,
      isResubmission: true,
      rejectionNote: rejectionNote.trim(),
      fullName: fullName.trim() == 'Teknisi' ? '' : fullName.trim(),
      phone: cleanPhone,
      email: email.trim(),
      pin: pin.trim(),
      domisiliKota: domisiliKota.trim(),
      skills: parsedSkills,
      experience: parsedExperience,
      tools: parsedTools,
    );
    notifyListeners();
  }

  void reset() {
    data = TechnicianRegistrationData();
    clearDraftFromPrefs();
    notifyListeners();
  }
}
