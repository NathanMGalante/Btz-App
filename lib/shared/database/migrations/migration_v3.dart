/// v3: motivo do conflito quando o servidor recusa a alteração (422, 409 E34).
const List<String> migrationV3 = [
  'ALTER TABLE orders ADD COLUMN conflict_reason TEXT',
];
