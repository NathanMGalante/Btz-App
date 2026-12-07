import 'package:field_orders/modules/auth/models/user.dart';

class Auth {
  const Auth({
    required this.accessToken,
    required this.expiresAt,
    required this.user,
  });

  factory Auth.fromMap(Map<String, dynamic> map) {
    return Auth(
      accessToken: map['access_token'] as String,
      expiresAt: DateTime.parse(map['expires_at'] as String),
      user: User.fromMap(map['user'] as Map<String, dynamic>),
    );
  }

  final String accessToken;
  final DateTime expiresAt;
  final User user;

  Map<String, dynamic> toMap() => {
    'access_token': accessToken,
    'expires_at': expiresAt.toIso8601String(),
    'user': user.toMap(),
  };

  @override
  String toString() => 'Auth(expiresAt: $expiresAt, user: $user)';
}
