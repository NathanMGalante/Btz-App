import 'dart:convert';

import 'package:field_orders/shared/models/sync_status.dart';

class Customer {
  const Customer({
    required this.uuid,
    required this.name,
    required this.document,
    this.city,
    this.state,
    this.phone,
    required this.createdAt,
    this.syncStatus = SyncStatus.synced,
    this.conflictReason,
    this.serverSnapshot,
  });

  factory Customer.fromMap(Map<String, dynamic> map) {
    final snapshot = map['server_snapshot'] as String?;
    return Customer(
      uuid: map['uuid'] as String,
      name: map['name'] as String,
      document: map['document'] as String,
      city: map['city'] as String?,
      state: map['state'] as String?,
      phone: map['phone'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      syncStatus: SyncStatus.fromColumns(
        map['sync_status'] as String?,
        serverSnapshot: snapshot,
        conflictReason: map['conflict_reason'],
      ),
      conflictReason: map['conflict_reason'] as String?,
      serverSnapshot: snapshot == null
          ? null
          : Customer.fromMap(jsonDecode(snapshot) as Map<String, dynamic>),
    );
  }

  final String uuid;
  final String name;

  final String document;
  final String? city;
  final String? state;
  final String? phone;
  final DateTime createdAt;
  final SyncStatus syncStatus;

  final String? conflictReason;

  final Customer? serverSnapshot;

  Map<String, dynamic> toMap() => {
    'uuid': uuid,
    'name': name,
    'document': document,
    'city': city,
    'state': state,
    'phone': phone,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  Map<String, dynamic> toPayload() => {
    'name': name,
    'document': document,
    'city': city,
    'state': state,
    'phone': phone,
  };

  Customer copyWith({
    String? name,
    String? document,
    String? city,
    String? state,
    String? phone,
    bool shouldClearPhone = false,
  }) => Customer(
    uuid: uuid,
    name: name ?? this.name,
    document: document ?? this.document,
    city: city ?? this.city,
    state: state ?? this.state,
    phone: shouldClearPhone ? null : phone ?? this.phone,
    createdAt: createdAt,
    syncStatus: syncStatus,
    conflictReason: conflictReason,
    serverSnapshot: serverSnapshot,
  );

  @override
  String toString() =>
      'Customer(uuid: $uuid, name: $name, document: $document, city: $city, state: $state, phone: $phone, createdAt: $createdAt, syncStatus: ${syncStatus.name}, conflictReason: $conflictReason)';
}
