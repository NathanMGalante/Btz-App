import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => const SecureStorageService(FlutterSecureStorage()),
);

final restClientProvider = Provider<RestClient>((ref) {
  final client = RestClient(ref.watch(secureStorageProvider));
  ref.onDispose(client.dispose);
  return client;
});
