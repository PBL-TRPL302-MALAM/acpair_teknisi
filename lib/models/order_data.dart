import 'package:flutter/foundation.dart';

class TechnicianAccount {
  final String name;
  final String phone;
  final double rating;
  final int reviewsCount;
  final String partnerId;
  final bool isApproved;
  bool isOnline;

  TechnicianAccount({
    this.name = 'Budi Santoso',
    this.phone = '081290441823',
    this.rating = 4.9,
    this.reviewsCount = 128,
    this.partnerId = 'REG-88924',
    this.isApproved = true,
    this.isOnline = true,
  });
}

class ACUnitItem {
  final String title;
  final String location;
  final String freonType;
  final String serviceDescription;

  const ACUnitItem({
    required this.title,
    required this.location,
    required this.freonType,
    required this.serviceDescription,
  });
}

class OrderModel {
  final String id;
  final String customerName;
  final String serviceTitle;
  final String address;
  final String distance;
  final String time;
  final String price;
  final String notes;
  final String landmark;
  final String paymentMethod;
  final List<ACUnitItem> units;
  bool isAccepted;

  OrderModel({
    required this.id,
    required this.customerName,
    required this.serviceTitle,
    required this.address,
    required this.distance,
    required this.time,
    required this.price,
    required this.notes,
    required this.landmark,
    required this.paymentMethod,
    required this.units,
    this.isAccepted = false,
  });
}

class OrderState extends ChangeNotifier {
  static final OrderState _instance = OrderState._internal();
  factory OrderState() => _instance;
  OrderState._internal();

  final TechnicianAccount technician = TechnicianAccount();

  bool isOnline = true;
  bool hasIncomingOrder = true;
  bool hasActiveOrder = false;
  int completedCount = 2;
  String? lastRejectReason;

  int get inProgressCount => hasActiveOrder ? 1 : 0;
  int get totalOrdersToday => (hasIncomingOrder || hasActiveOrder) ? 4 : 3;

  void toggleOnline(bool value) {
    isOnline = value;
    technician.isOnline = value;
    notifyListeners();
  }

  final OrderModel incomingOrder = OrderModel(
    id: '#ORD-98214',
    customerName: 'Ibu Ratna Dewi',
    serviceTitle: 'Cuci AC & Cek Freon (2 Unit)',
    address: 'Jl. Melati Indah No. 12, RT 04/RW 02, Kebayoran Baru, Jakarta Selatan',
    distance: '1.8 km (8 mnt perjalanan)',
    time: 'Hari ini, 10:30 WIB',
    price: 'Rp 175.000',
    notes: '“AC ruang tamu agak berisik dan terasa kurang dingin sejak 3 hari lalu. Mohon cek tekanan freon.”',
    landmark: 'Pagar hitam, rumah tingkat dua seberang taman cluster.',
    paymentMethod: 'QRIS',
    units: const [
      ACUnitItem(
        title: 'Daikin Inverter 1.5 PK',
        location: '1 Unit Ruang Tamu',
        freonType: 'R-32',
        serviceDescription: 'Cuci & Pengecekan Lengkap',
      ),
      ACUnitItem(
        title: 'Panasonic Standar 1 PK',
        location: '1 Unit Kamar Utama',
        freonType: 'R-410A',
        serviceDescription: 'Cuci Rutin',
      ),
    ],
  );

  void acceptOrder() {
    incomingOrder.isAccepted = true;
    hasActiveOrder = true;
    hasIncomingOrder = false;
    notifyListeners();
  }

  void rejectOrder({String reason = 'Jarak terlalu jauh dari lokasi saat ini'}) {
    incomingOrder.isAccepted = false;
    hasActiveOrder = false;
    hasIncomingOrder = false;
    lastRejectReason = reason;
    notifyListeners();
  }

  void completeOrder() {
    hasActiveOrder = false;
    completedCount++;
    notifyListeners();
  }

  void resetIncomingOrder() {
    hasIncomingOrder = true;
    hasActiveOrder = false;
    incomingOrder.isAccepted = false;
    lastRejectReason = null;
    notifyListeners();
  }
}
