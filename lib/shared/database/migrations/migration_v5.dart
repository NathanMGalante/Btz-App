const List<String> migrationV5 = [
  'ALTER TABLE customers ADD COLUMN server_snapshot TEXT',
  'ALTER TABLE products ADD COLUMN server_snapshot TEXT',
];
