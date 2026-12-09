const List<String> migrationV2 = [
  'ALTER TABLE orders ADD COLUMN server_snapshot TEXT',
  '''
  CREATE TABLE app_settings (
    owner_user_uuid TEXT NOT NULL,
    key TEXT NOT NULL,
    value TEXT NOT NULL,
    PRIMARY KEY (owner_user_uuid, key)
  )
  ''',
];
