const List<String> migrationV4 = [
  '''
  ALTER TABLE customers ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('synced', 'pending', 'conflict'))
  ''',
  'ALTER TABLE customers ADD COLUMN conflict_reason TEXT',
  '''
  ALTER TABLE products ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('synced', 'pending', 'conflict'))
  ''',
  'ALTER TABLE products ADD COLUMN conflict_reason TEXT',
  '''
  CREATE TABLE catalog_sync_queue (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner_user_uuid TEXT NOT NULL,
    entity TEXT NOT NULL CHECK (entity IN ('customer', 'product')),
    entity_uuid TEXT NOT NULL,
    operation TEXT NOT NULL CHECK (operation IN ('create', 'update', 'delete')),
    payload TEXT NOT NULL,
    created_at TEXT NOT NULL
  )
  ''',
  'CREATE INDEX idx_catalog_sync_queue_owner ON catalog_sync_queue (owner_user_uuid, id)',
  'CREATE INDEX idx_catalog_sync_queue_entity ON catalog_sync_queue (entity_uuid)',
];
