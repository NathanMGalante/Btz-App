import 'package:field_orders/shared/database/database_tables.dart';

enum CatalogEntity {
  customer,
  product;

  String get table => switch (this) {
    customer => CustomersTable.name,
    product => ProductsTable.name,
  };
}
