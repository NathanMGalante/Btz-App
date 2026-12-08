import 'dart:convert';

import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/orders/models/order_field.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/utils/list_utils.dart';
import 'package:field_orders/shared/utils/number_utils.dart';

class Order {
  const Order({
    this.localId,
    this.serverUuid,
    required this.status,
    required this.customerUuid,
    required this.customerName,
    this.customerDocument,
    this.sellerUuid,
    this.sellerName,
    this.notes,
    required this.total,
    this.version,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.synced,
    this.items = const [],
    this.serverSnapshot,
    this.conflictReason,
    this.isPendingDeletion = false,
  });

  factory Order.fromMap(Map<String, dynamic> map) {
    final customer = map['customer'] as Map<String, dynamic>;
    final seller = map['seller'] as Map<String, dynamic>?;
    return Order(
      serverUuid: map['uuid'] as String,
      status: OrderStatus.values.byName(map['status'] as String),
      customerUuid: customer['uuid'] as String,
      customerName: customer['name'] as String,
      customerDocument: customer['document'] as String?,
      sellerUuid: seller?['uuid'] as String?,
      sellerName: seller?['name'] as String?,
      notes: map['notes'] as String?,
      total: NumberUtils.parse(map['total']),
      version: map['version'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      items: ListUtils.map(map['items'], OrderItem.fromMap),
    );
  }

  factory Order.fromRow(
    Map<String, Object?> row, {
    List<Map<String, Object?>> items = const [],
  }) {
    final snapshot = row[OrdersTable.serverSnapshot] as String?;
    return Order(
      localId: row[OrdersTable.localId] as int?,
      serverUuid: row[OrdersTable.serverUuid] as String?,
      status: OrderStatus.values.byName(row[OrdersTable.status]! as String),
      customerUuid: row[OrdersTable.customerUuid]! as String,
      customerName: row[OrdersTable.customerName]! as String,
      customerDocument: row[OrdersTable.customerDocument] as String?,
      sellerUuid: row[OrdersTable.sellerUuid] as String?,
      sellerName: row[OrdersTable.sellerName] as String?,
      notes: row[OrdersTable.notes] as String?,
      total: NumberUtils.parse(row[OrdersTable.total]),
      version: row[OrdersTable.version] as int?,
      createdAt: DateTime.parse(row[OrdersTable.createdAt]! as String),
      updatedAt: DateTime.parse(row[OrdersTable.updatedAt]! as String),
      syncStatus: SyncStatus.fromColumns(
        row[OrdersTable.syncStatus]! as String,
        serverSnapshot: snapshot,
        conflictReason: row[OrdersTable.conflictReason],
      ),
      items: items.map(OrderItem.fromMap).toList(),
      serverSnapshot: snapshot == null
          ? null
          : Order.fromMap(jsonDecode(snapshot) as Map<String, dynamic>),
      conflictReason: row[OrdersTable.conflictReason] as String?,
      isPendingDeletion: row[OrdersTable.pendingDeletion] == 1,
    );
  }

  static num totalOf(List<OrderItem> items) =>
      items.fold(0, (sum, item) => sum + item.subtotalInCents) / 100;

  final int? localId;

  final String? serverUuid;
  final OrderStatus status;
  final String customerUuid;
  final String customerName;
  final String? customerDocument;
  final String? sellerUuid;
  final String? sellerName;
  final String? notes;

  final num total;
  final int? version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final List<OrderItem> items;

  final Order? serverSnapshot;

  final String? conflictReason;

  final bool isPendingDeletion;

  bool get isCreatedOffline => serverUuid == null;

  bool get isRejected => syncStatus == SyncStatus.rejected;

  OrderStatus get editableStatus => switch (syncStatus) {
    SyncStatus.conflict => serverSnapshot?.status ?? status,
    SyncStatus.rejected when status == OrderStatus.sent => OrderStatus.draft,
    _ => status,
  };

  String get displayStatusLabel =>
      syncStatus != SyncStatus.synced && status != OrderStatus.draft
      ? SyncStatus.pending.label
      : status.label;

  bool get canEdit => editableStatus == OrderStatus.draft;

  static const invalidTransitionMessage = 'Mudança de status não permitida.';
  static const onlyOwnerSendsMessage =
      'Só o dono do pedido ou o administrador pode enviá-lo.';
  static const onlyAdminInvoicesMessage = 'Só o administrador pode faturar.';

  String? statusChangeBlockReason(User user, OrderStatus target) {
    if (status.next != target) return invalidTransitionMessage;
    return switch (target) {
      OrderStatus.sent when !user.isAdmin && sellerUuid != user.uuid =>
        onlyOwnerSendsMessage,
      OrderStatus.invoiced when !user.isAdmin => onlyAdminInvoicesMessage,
      _ => null,
    };
  }

  List<OrderStatus> allowedStatusTargets(User user) => [
    for (final target in OrderStatus.values)
      if (statusChangeBlockReason(user, target) == null) target,
  ];

  Set<OrderField> differencesFrom(Order other) => {
    if (status != other.status) OrderField.status,
    if (customerUuid != other.customerUuid) OrderField.customer,
    if ((notes ?? '') != (other.notes ?? '')) OrderField.notes,
    if (!hasSameItems(items, other.items)) OrderField.items,
  };

  Map<String, dynamic> toMap() => {
    'uuid': serverUuid,
    'status': status.name,
    'customer': {
      'uuid': customerUuid,
      'name': customerName,
      'document': customerDocument,
    },
    'seller': sellerUuid == null
        ? null
        : {'uuid': sellerUuid, 'name': sellerName},
    'notes': notes,
    'total': NumberUtils.toApi(total),
    'version': version,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'items': items.map((item) => item.toMap()).toList(),
  };

  Map<String, Object?> toRow() => {
    if (localId != null) OrdersTable.localId: localId,
    OrdersTable.serverUuid: serverUuid,
    OrdersTable.status: status.name,
    OrdersTable.customerUuid: customerUuid,
    OrdersTable.customerName: customerName,
    OrdersTable.customerDocument: customerDocument,
    OrdersTable.sellerUuid: sellerUuid,
    OrdersTable.sellerName: sellerName,
    OrdersTable.notes: notes,
    OrdersTable.total: total,
    OrdersTable.version: version,
    OrdersTable.createdAt: createdAt.toUtc().toIso8601String(),
    OrdersTable.updatedAt: updatedAt.toUtc().toIso8601String(),
  };

  Order copyWith({
    OrderStatus? status,
    String? customerUuid,
    String? customerName,
    String? customerDocument,
    String? notes,
    bool shouldClearNotes = false,
    num? total,
    int? version,
    DateTime? updatedAt,
    List<OrderItem>? items,
  }) => Order(
    localId: localId,
    serverUuid: serverUuid,
    status: status ?? this.status,
    customerUuid: customerUuid ?? this.customerUuid,
    customerName: customerName ?? this.customerName,
    customerDocument: customerDocument ?? this.customerDocument,
    sellerUuid: sellerUuid,
    sellerName: sellerName,
    notes: shouldClearNotes ? null : notes ?? this.notes,
    total: total ?? this.total,
    version: version ?? this.version,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus,
    items: items ?? this.items,
    serverSnapshot: serverSnapshot,
    conflictReason: conflictReason,
    isPendingDeletion: isPendingDeletion,
  );

  static bool hasSameItems(List<OrderItem> a, List<OrderItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].productUuid != b[i].productUuid ||
          a[i].quantity != b[i].quantity) {
        return false;
      }
    }
    return true;
  }

  @override
  String toString() =>
      'Order(localId: $localId, serverUuid: $serverUuid, status: ${status.name}, customerName: $customerName, total: $total, version: $version, syncStatus: ${syncStatus.name}, items: ${items.length})';
}
