import 'dart:convert';

import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/orders/models/order_field.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/utils/list_utils.dart';
import 'package:field_orders/shared/utils/number_utils.dart';

/// Pedido como o app usa: vem da API ou do SQLite e guarda o estado de sync (R7).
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

  /// Pedido no formato da API.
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

  /// Linha da tabela `orders`; [items] vêm de `order_items`.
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

  /// Total calculado no aparelho; soma em centavos evita `0.1 + 0.2`.
  static num totalOf(List<OrderItem> items) =>
      items.fold(0, (sum, item) => sum + item.subtotalInCents) / 100;

  final int? localId;

  /// Nulo enquanto o pedido criado offline não chega ao servidor.
  final String? serverUuid;
  final OrderStatus status;
  final String customerUuid;
  final String customerName;
  final String? customerDocument;
  final String? sellerUuid;
  final String? sellerName;
  final String? notes;

  /// A API manda string (`"50.85"`); aqui vira número.
  final num total;
  final int? version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final List<OrderItem> items;

  /// Versão do servidor guardada no conflito de versão (E35).
  final Order? serverSnapshot;

  /// Mensagem do servidor quando ele recusou a alteração (422, 409 E34,
  /// 404) ou o cadastro do pedido sumiu; nula no conflito de versão (E35).
  final String? conflictReason;

  /// Exclusão do pedido está na fila; no conflito, a tela fala de exclusão.
  final bool isPendingDeletion;

  bool get isCreatedOffline => serverUuid == null;

  /// Recusado pelo servidor ("Erro"): sem versão para comparar, só o motivo.
  bool get isRejected => syncStatus == SyncStatus.rejected;

  /// Status que decide se dá para editar ou excluir. No conflito vale o do
  /// servidor; recusado após "Enviar" está `sent` só no aparelho: no
  /// servidor ainda é rascunho.
  OrderStatus get editableStatus => switch (syncStatus) {
    SyncStatus.conflict => serverSnapshot?.status ?? status,
    SyncStatus.rejected when status == OrderStatus.sent => OrderStatus.draft,
    _ => status,
  };

  /// Status mostrado no card e no detalhe. Enviado/faturado ainda não
  /// sincronizado (pendente ou em conflito) aparece "Pendente": o servidor
  /// ainda não aceitou.
  String get displayStatusLabel =>
      syncStatus != SyncStatus.synced && status != OrderStatus.draft
      ? SyncStatus.pending.label
      : status.label;

  /// Conflito e recusa também: editar e salvar reenvia.
  bool get canEdit => editableStatus == OrderStatus.draft;

  static const invalidTransitionMessage = 'Mudança de status não permitida.';
  static const onlyOwnerSendsMessage =
      'Só o dono do pedido ou o administrador pode enviá-lo.';
  static const onlyAdminInvoicesMessage = 'Só o administrador pode faturar.';

  /// Regra única de status, igual à API: draft → sent (dono ou admin);
  /// sent → invoiced (só admin). Motivo de [user] não poder levar o pedido
  /// a [target]; `null` quando pode.
  String? statusChangeBlockReason(User user, OrderStatus target) {
    if (status.next != target) return invalidTransitionMessage;
    return switch (target) {
      OrderStatus.sent when !user.isAdmin && sellerUuid != user.uuid =>
        onlyOwnerSendsMessage,
      OrderStatus.invoiced when !user.isAdmin => onlyAdminInvoicesMessage,
      _ => null,
    };
  }

  /// Destinos que [user] pode escolher agora (vazio ou um só).
  List<OrderStatus> allowedStatusTargets(User user) => [
    for (final target in OrderStatus.values)
      if (statusChangeBlockReason(user, target) == null) target,
  ];

  /// Campos que diferem de [other] (diff do conflito).
  Set<OrderField> differencesFrom(Order other) => {
    if (status != other.status) OrderField.status,
    if (customerUuid != other.customerUuid) OrderField.customer,
    if ((notes ?? '') != (other.notes ?? '')) OrderField.notes,
    if (!hasSameItems(items, other.items)) OrderField.items,
  };

  /// Formato da API; também é o que vai para `server_snapshot`.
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

  /// Colunas de `orders`. Datas em ISO-8601 UTC: a ordenação é por texto.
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

  /// [shouldClearNotes] apaga a observação (`notes: null` sozinho mantém a atual).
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

  /// Mesmo produto e quantidade, na mesma ordem.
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
