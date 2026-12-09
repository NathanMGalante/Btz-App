import 'package:field_orders/modules/auth/models/user_type.dart';

class User {
  const User({
    required this.uuid,
    required this.name,
    required this.email,
    required this.type,
    required this.createdAt,
  });

  factory User.fromMap(Map<String, dynamic> map) => User(
    uuid: map['uuid'] as String,
    name: map['name'] as String,
    email: map['email'] as String,
    type: UserType.values.byName(map['type'] as String),
    createdAt: DateTime.parse(map['created_at'] as String),
  );

  final String uuid;
  final String name;
  final String email;
  final UserType type;
  final DateTime createdAt;

  bool get isAdmin => type == UserType.admin;

  Map<String, dynamic> toMap() => {
    'uuid': uuid,
    'name': name,
    'email': email,
    'type': type.name,
    'created_at': createdAt.toIso8601String(),
  };

  @override
  String toString() =>
      'User(uuid: $uuid, name: $name, email: $email, type: ${type.name}, '
      'createdAt: $createdAt)';
}
