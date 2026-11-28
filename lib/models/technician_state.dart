import 'package:flutter/foundation.dart';

class TechnicianRegistrationData {
  int? teknisiId;
  bool isResubmission;
  String rejectionNote;
  String fullName;
  String phone;
  String pin;
  String domisiliKota;
  double? latitude;
  double? longitude;
  List<String> skills;
  String experience;
  List<String> tools;
  String otp;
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
    this.pin = '',
    this.domisiliKota = '',
    this.latitude,
    this.longitude,
    List<String>? skills,
    this.experience = '',
    List<String>? tools,
    this.otp = '',
    this.ktpFilePath,
    this.ktpFileName = '',
    this.ktpFileSize = '',
    this.certificateFilePath,
    this.certificateFileName = '',
    this.certificateFileSize = '',
    this.partnerId = '',
  })  : skills = skills ?? <String>[],
        tools = tools ?? <String>[];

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

  void updateName(String name) {
    data.fullName = name;
    notifyListeners();
  }

  void updatePhone(String phone) {
    data.phone = phone;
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
    notifyListeners();
  }
}
