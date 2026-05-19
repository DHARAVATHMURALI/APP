// lib/models/auth_model.dart
//
// Auth-related data models for WhatsApp OTP login flow.

class AuthUser {
  final String id;
  final String mobile;
  final String? name;
  final String token; // JWT

  const AuthUser({
    required this.id,
    required this.mobile,
    this.name,
    required this.token,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id:     json['userId'] as String?  ?? json['_id'] as String? ?? '',
      mobile: json['mobile'] as String?  ?? '',
      name:   json['name']   as String?,
      token:  json['token']  as String?  ?? json['jwt'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': id,
        'mobile': mobile,
        if (name != null) 'name': name,
        'token': token,
      };
}
