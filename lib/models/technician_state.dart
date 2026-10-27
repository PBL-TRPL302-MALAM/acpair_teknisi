import 'package:flutter/foundation.dart';

class TechnicianRegistrationData {
  String fullName;
  String phone;
  List<String> skills;
  String experience;
  List<String> tools;
  String otp;
  String ktpFileName;
  String ktpFileSize;
  String certificateFileName;
  String certificateFileSize;
  String partnerId;

  TechnicianRegistrationData({
    this.fullName = 'Bambang Prakoso',
    this.phone = '812-3456-7890',
    List<String>? skills,
    this.experience = '1 - 3 Tahun',
    List<String>? tools,
    this.otp = '582',
    this.ktpFileName = 'selfie_ktp_bambang.jpg',
    this.ktpFileSize = '2.1 MB',
    this.certificateFileName = 'Sertifikat_Teknisi_Pe',
    this.certificateFileSize = '1.4 MB • Valid hingga 2027',
    this.partnerId = 'REG-88924',
  })  : skills = skills ??
            [
              'Cuci AC Inverter',
              'Flaring & Las Pipa',
              'Isi Freon R32 / R410A',
            ],
        tools = tools ??
            [
              'Manifold Gauge & Pompa Vakum',
              'Jet Cleaner AC & Terpal Plastik',
            ];
}

class TechnicianState extends ChangeNotifier {
  static final TechnicianState _instance = TechnicianState._internal();
  factory TechnicianState() => _instance;
  TechnicianState._internal();

  final TechnicianRegistrationData data = TechnicianRegistrationData();

  void updateName(String name) {
    data.fullName = name;
    notifyListeners();
  }

  void updatePhone(String phone) {
    data.phone = phone;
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
}
