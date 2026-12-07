// Nomes de tabelas e colunas usados pelos DAOs, para não espalhar strings.

/// Pedidos: `local_id` é a chave do aparelho; `server_uuid` chega após o sync.
abstract final class OrdersTable {
  static const String name = 'orders';
  static const String localId = 'local_id';
  static const String serverUuid = 'server_uuid';
  static const String ownerUserUuid = 'owner_user_uuid';
  static const String status = 'status';
  static const String customerUuid = 'customer_uuid';
  static const String customerName = 'customer_name';
  static const String customerDocument = 'customer_document';
  static const String sellerUuid = 'seller_uuid';
  static const String sellerName = 'seller_name';
  static const String notes = 'notes';
  static const String total = 'total';
  static const String version = 'version';
  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
  static const String syncStatus = 'sync_status';
  static const String serverSnapshot = 'server_snapshot';
  static const String conflictReason = 'conflict_reason';

  /// Alias da coluna calculada pelo DAO: 1 se há exclusão do pedido na fila.
  static const String pendingDeletion = 'pending_deletion';
}

/// Itens do pedido, ordenados por `position`.
abstract final class OrderItemsTable {
  static const String name = 'order_items';
  static const String id = 'id';
  static const String orderLocalId = 'order_local_id';
  static const String productUuid = 'product_uuid';
  static const String productName = 'product_name';
  static const String quantity = 'quantity';
  static const String unitPrice = 'unit_price';
  static const String position = 'position';
}

/// Cache dos clientes do servidor e dos criados/editados offline.
abstract final class CustomersTable {
  static const String name = 'customers';
  static const String uuid = 'uuid';
  static const String customerName = 'name';
  static const String document = 'document';
  static const String city = 'city';
  static const String state = 'state';
  static const String phone = 'phone';
  static const String createdAt = 'created_at';
  static const String syncStatus = 'sync_status';
  static const String serverSnapshot = 'server_snapshot';
  static const String conflictReason = 'conflict_reason';
}

/// Cache dos produtos do servidor e dos criados/editados offline.
abstract final class ProductsTable {
  static const String name = 'products';
  static const String uuid = 'uuid';
  static const String sku = 'sku';
  static const String productName = 'name';
  static const String unit = 'unit';
  static const String price = 'price';
  static const String active = 'active';
  static const String createdAt = 'created_at';
  static const String syncStatus = 'sync_status';
  static const String serverSnapshot = 'server_snapshot';
  static const String conflictReason = 'conflict_reason';
}

/// Cache só leitura dos usuários do candidato (`GET /candidate/users`).
abstract final class UsersTable {
  static const String name = 'users';
  static const String uuid = 'uuid';
  static const String userName = 'name';
  static const String email = 'email';
  static const String type = 'type';
  static const String createdAt = 'created_at';
}

/// Fila FIFO de alterações a enviar; `id` define a ordem.
abstract final class SyncQueueTable {
  static const String name = 'sync_queue';
  static const String id = 'id';
  static const String ownerUserUuid = 'owner_user_uuid';
  static const String orderLocalId = 'order_local_id';
  static const String operation = 'operation';
  static const String payload = 'payload';
  static const String createdAt = 'created_at';
}

/// Fila FIFO de clientes/produtos a enviar, antes da [SyncQueueTable].
abstract final class CatalogSyncQueueTable {
  static const String name = 'catalog_sync_queue';
  static const String id = 'id';
  static const String ownerUserUuid = 'owner_user_uuid';
  static const String entity = 'entity';
  static const String entityUuid = 'entity_uuid';
  static const String operation = 'operation';
  static const String payload = 'payload';
  static const String createdAt = 'created_at';
}

/// Preferências por usuário (ex.: tema, biometria).
abstract final class AppSettingsTable {
  static const String name = 'app_settings';
  static const String ownerUserUuid = 'owner_user_uuid';
  static const String key = 'key';
  static const String value = 'value';
}
