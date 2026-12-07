import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';

/// Armazenamento seguro de credenciais.
final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => const SecureStorageService(FlutterSecureStorage()),
);

/// Cliente HTTP único; fechado junto com o container.
final restClientProvider = Provider<RestClient>((ref) {
  final client = RestClient(ref.watch(secureStorageProvider));
  ref.onDispose(client.dispose);
  return client;
});
