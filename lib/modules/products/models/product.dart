import 'dart:convert';

import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/utils/number_utils.dart';

/// Produto do catálogo; vem da API e fica em cache na tabela `products`.
class Product {
  const Product({
    required this.uuid,
    required this.sku,
    required this.name,
    required this.unit,
    required this.price,
    required this.isActive,
    required this.createdAt,
    this.syncStatus = SyncStatus.synced,
    this.conflictReason,
    this.serverSnapshot,
  });

  /// Produto no formato da API.
  factory Product.fromMap(Map<String, dynamic> map) => Product(
    uuid: map['uuid'] as String,
    sku: map['sku'] as String,
    name: map['name'] as String,
    unit: ProductUnit.fromCode(map['unit'] as String?),
    price: NumberUtils.parse(map['price']),
    isActive: map['active'] as bool,
    createdAt: DateTime.parse(map['created_at'] as String),
  );

  /// Linha da tabela `products` (`active` como 0/1).
  factory Product.fromRow(Map<String, Object?> row) {
    final snapshot = row[ProductsTable.serverSnapshot] as String?;
    return Product(
      uuid: row[ProductsTable.uuid]! as String,
      sku: row[ProductsTable.sku]! as String,
      name: row[ProductsTable.productName]! as String,
      unit: ProductUnit.fromCode(row[ProductsTable.unit] as String?),
      price: NumberUtils.parse(row[ProductsTable.price]),
      isActive: row[ProductsTable.active] == 1,
      createdAt: DateTime.parse(row[ProductsTable.createdAt]! as String),
      syncStatus: SyncStatus.fromColumns(
        row[ProductsTable.syncStatus] as String?,
        serverSnapshot: snapshot,
        conflictReason: row[ProductsTable.conflictReason],
      ),
      conflictReason: row[ProductsTable.conflictReason] as String?,
      // Snapshot fica no formato da API ([toMap]).
      serverSnapshot: snapshot == null
          ? null
          : Product.fromMap(jsonDecode(snapshot) as Map<String, dynamic>),
    );
  }

  final String uuid;
  final String sku;
  final String name;

  /// `null` = sigla fora do enum da API (produto antigo); o form obriga trocar.
  final ProductUnit? unit;

  /// A API manda string (`"18.90"`); aqui vira número.
  final num price;
  final bool isActive;
  final DateTime createdAt;
  final SyncStatus syncStatus;

  /// Motivo do servidor no `conflict` e no `rejected`.
  final String? conflictReason;

  /// Produto do servidor que já usa o sku (409), para comparar no `conflict`.
  final Product? serverSnapshot;

  Map<String, dynamic> toMap() => {
    'uuid': uuid,
    'sku': sku,
    'name': name,
    'unit': unit?.code,
    'price': NumberUtils.toApi(price),
    'active': isActive,
    'created_at': createdAt.toIso8601String(),
  };

  Map<String, Object?> toRow() => {
    ProductsTable.uuid: uuid,
    ProductsTable.sku: sku,
    ProductsTable.productName: name,
    // Coluna NOT NULL: sigla desconhecida fica vazia até o produto ser editado.
    ProductsTable.unit: unit?.code ?? '',
    ProductsTable.price: price,
    ProductsTable.active: isActive ? 1 : 0,
    ProductsTable.createdAt: createdAt.toUtc().toIso8601String(),
  };

  /// Corpo de POST/PUT `/candidate/products` (`price` numérico).
  Map<String, dynamic> toPayload() => {
    'sku': sku,
    'name': name,
    'unit': unit?.code,
    'price': price,
    'active': isActive,
  };

  Product copyWith({
    String? sku,
    String? name,
    ProductUnit? unit,
    num? price,
    bool? isActive,
  }) => Product(
    uuid: uuid,
    sku: sku ?? this.sku,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    price: price ?? this.price,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt,
    syncStatus: syncStatus,
    conflictReason: conflictReason,
    serverSnapshot: serverSnapshot,
  );

  @override
  String toString() =>
      'Product(uuid: $uuid, sku: $sku, name: $name, unit: ${unit?.code}, price: $price, isActive: $isActive, createdAt: $createdAt, syncStatus: ${syncStatus.name}, conflictReason: $conflictReason)';
}
