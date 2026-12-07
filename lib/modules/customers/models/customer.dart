import 'dart:convert';

import 'package:field_orders/shared/models/sync_status.dart';

/// Mesmas chaves na API e na tabela `customers`.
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
      // A API não manda: só a linha do cache tem estado de envio.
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

  /// CNPJ.
  final String document;
  final String? city;
  final String? state;
  final String? phone;
  final DateTime createdAt;
  final SyncStatus syncStatus;

  /// Motivo do servidor no `conflict` e no `rejected`.
  final String? conflictReason;

  /// Cliente do servidor que já usa o CNPJ (409), para comparar no `conflict`.
  final Customer? serverSnapshot;

  /// Data em ISO-8601 UTC: o cache ordena por texto.
  Map<String, dynamic> toMap() => {
    'uuid': uuid,
    'name': name,
    'document': document,
    'city': city,
    'state': state,
    'phone': phone,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  /// Corpo de POST/PUT `/candidate/customers`.
  Map<String, dynamic> toPayload() => {
    'name': name,
    'document': document,
    'city': city,
    'state': state,
    'phone': phone,
  };

  /// `shouldClearPhone` apaga o telefone (`phone: null` sozinho mantém o atual);
  /// o PUT manda `null` e o servidor apaga o valor. Cidade e UF são
  /// obrigatórias no contrato.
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
