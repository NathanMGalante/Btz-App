// SQL literal de propósito: migration aplicada não muda, mesmo se as
// constantes de [database_tables.dart] forem renomeadas depois.
const List<String> migrationV1 = [
  '''
  CREATE TABLE orders (
    local_id INTEGER PRIMARY KEY AUTOINCREMENT,
    server_uuid TEXT,
    owner_user_uuid TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('draft', 'sent', 'invoiced')),
    customer_uuid TEXT NOT NULL,
    customer_name TEXT NOT NULL,
    customer_document TEXT,
    seller_uuid TEXT,
    seller_name TEXT,
    notes TEXT,
    total TEXT NOT NULL,
    version INTEGER,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    sync_status TEXT NOT NULL
      CHECK (sync_status IN ('synced', 'pending', 'conflict')),
    UNIQUE (owner_user_uuid, server_uuid)
  )
  ''',
  'CREATE INDEX idx_orders_owner_created ON orders (owner_user_uuid, created_at DESC)',
  '''
  CREATE TABLE order_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_local_id INTEGER NOT NULL
      REFERENCES orders (local_id) ON DELETE CASCADE,
    product_uuid TEXT NOT NULL,
    product_name TEXT NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price TEXT NOT NULL,
    position INTEGER NOT NULL,
    UNIQUE (order_local_id, position)
  )
  ''',
  '''
  CREATE TABLE customers (
    uuid TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    document TEXT NOT NULL,
    city TEXT,
    state TEXT,
    phone TEXT,
    created_at TEXT NOT NULL
  )
  ''',
  'CREATE INDEX idx_customers_created ON customers (created_at DESC)',
  '''
  CREATE TABLE products (
    uuid TEXT PRIMARY KEY,
    sku TEXT NOT NULL,
    name TEXT NOT NULL,
    unit TEXT NOT NULL,
    price TEXT NOT NULL,
    active INTEGER NOT NULL CHECK (active IN (0, 1)),
    created_at TEXT NOT NULL
  )
  ''',
  'CREATE INDEX idx_products_name ON products (name COLLATE NOCASE)',
  '''
  CREATE TABLE sync_queue (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner_user_uuid TEXT NOT NULL,
    order_local_id INTEGER NOT NULL
      REFERENCES orders (local_id) ON DELETE CASCADE,
    operation TEXT NOT NULL
      CHECK (operation IN ('create', 'update', 'status', 'delete')),
    payload TEXT NOT NULL,
    created_at TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    last_error TEXT
  )
  ''',
  'CREATE INDEX idx_sync_queue_owner ON sync_queue (owner_user_uuid, id)',
  'CREATE INDEX idx_sync_queue_order ON sync_queue (order_local_id)',
];
