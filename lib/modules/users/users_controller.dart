import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/users/users_api.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class UsersController extends Notifier<void> {
  @override
  void build() {}

  Future<List<User>> fetchPage(int page) async {
    final dao = ref.read(usersDaoProvider);
    if (await ref.read(connectivityServiceProvider).isOnline()) {
      final response = await ref.read(usersApiProvider).list(page: page);
      await dao.upsertAll([for (final user in response.data) user.toMap()]);
    }
    final rows = await dao.fetchPage(
      limit: ApiConstants.defaultPageSize,
      offset: (page - 1) * ApiConstants.defaultPageSize,
    );
    return rows.map(User.fromMap).toList();
  }
}

final usersControllerProvider = NotifierProvider<UsersController, void>(
  UsersController.new,
);
