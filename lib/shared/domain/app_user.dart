import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole {
  tenant,
  landlord,
  admin;

  static UserRole parse(String? v) =>
      UserRole.values.firstWhere((e) => e.name == v, orElse: () => UserRole.tenant);
}

enum VerificationStatus {
  unverified,
  pending,
  verified,
  rejected;

  static VerificationStatus parse(String? v) => VerificationStatus.values
      .firstWhere((e) => e.name == v, orElse: () => VerificationStatus.unverified);
}

enum AccountStatus {
  active,
  suspended,
  banned;

  static AccountStatus parse(String? v) => AccountStatus.values
      .firstWhere((e) => e.name == v, orElse: () => AccountStatus.active);
}

class EmergencyContact {
  const EmergencyContact({this.name = '', this.relationship = '', this.phone = ''});
  final String name;
  final String relationship;
  final String phone;

  bool get isEmpty => name.isEmpty && relationship.isEmpty && phone.isEmpty;

  Map<String, dynamic> toMap() =>
      {'name': name, 'relationship': relationship, 'phone': phone};

  factory EmergencyContact.fromMap(Map<String, dynamic>? m) => EmergencyContact(
        name: (m?['name'] as String?) ?? '',
        relationship: (m?['relationship'] as String?) ?? '',
        phone: (m?['phone'] as String?) ?? '',
      );
}

/// Domain entity matching the `users/{uid}` Firestore document.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.phoneNumber,
    required this.role,
    this.verificationStatus = VerificationStatus.unverified,
    this.accountStatus = AccountStatus.active,
    this.verificationRejectReason,
    this.city = '',
    this.barangay = '',
    this.emergencyContact = const EmergencyContact(),
    this.createdAt,
  });

  final String uid;
  final String email;
  final String displayName;
  final String phoneNumber;
  final UserRole role;
  final VerificationStatus verificationStatus;
  final AccountStatus accountStatus;
  final String? verificationRejectReason;
  final String city;
  final String barangay;
  final EmergencyContact emergencyContact;
  final DateTime? createdAt;

  bool get isVerified => verificationStatus == VerificationStatus.verified;
  bool get isActive => accountStatus == AccountStatus.active;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final address = (d['address'] as Map<String, dynamic>?) ?? const {};
    return AppUser(
      uid: doc.id,
      email: (d['email'] as String?) ?? '',
      displayName: (d['displayName'] as String?) ?? '',
      phoneNumber: (d['phoneNumber'] as String?) ?? '',
      role: UserRole.parse(d['role'] as String?),
      verificationStatus:
          VerificationStatus.parse(d['verificationStatus'] as String?),
      accountStatus: AccountStatus.parse(d['accountStatus'] as String?),
      verificationRejectReason: d['verificationRejectReason'] as String?,
      city: (address['city'] as String?) ?? '',
      barangay: (address['barangay'] as String?) ?? '',
      emergencyContact: EmergencyContact.fromMap(
          d['emergencyContact'] as Map<String, dynamic>?),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
