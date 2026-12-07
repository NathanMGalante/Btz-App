/// v5: cliente/produto recusado por duplicidade (409) guarda o registro do
/// servidor em JSON para o usuário comparar, como `orders.server_snapshot`.
const List<String> migrationV5 = [
  'ALTER TABLE customers ADD COLUMN server_snapshot TEXT',
  'ALTER TABLE products ADD COLUMN server_snapshot TEXT',
];
