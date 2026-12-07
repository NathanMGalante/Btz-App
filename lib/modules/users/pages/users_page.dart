import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/users/users_controller.dart';
import 'package:field_orders/modules/users/widgets/user_card.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';

/// "Usuários do app" (só admin chega aqui, pelo Perfil). Só leitura; a lista
/// vem do cache, atualizado pela API quando há conexão.
class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  late final _pagingController = PagingController<int, User>(
    getNextPageKey: AppPagedList.nextPageKey,
    fetchPage: ref.read(usersControllerProvider.notifier).fetchPage,
  );

  @override
  void dispose() {
    _pagingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Usuários do app')),
    body: AppPagedList<User>(
      controller: _pagingController,
      emptyTitle: 'Nenhum usuário cadastrado',
      onRefresh: () async => _pagingController.reload(),
      itemBuilder: (context, user) => UserCard(user: user),
    ),
  );
}
