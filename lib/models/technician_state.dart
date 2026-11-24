import 'package:flutter/foundation.dart';

class TechnicianRegistrationData {
  String fullName;
  String phone;
  String pin;
  String domisiliKota;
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
    this.fullName = '',
    this.phone = '',
    this.pin = '',
    this.domisiliKota = '',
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

  void reset() {
    data = TechnicianRegistrationData();
    notifyListeners();
  }
}
