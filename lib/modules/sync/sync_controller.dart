import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/sync/sync_service.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

/// Dispara a fila ao ficar online com sessão válida, ao salvar um pedido no
/// aparelho e quando o usuário pede.
class SyncController extends Notifier<SyncState> {
  static const unexpectedErrorMessage =
      'Não foi possível sincronizar. Tente novamente.';

  Future<void>? _running;

  /// Dono do envio em [_running].
  String? _runningOwner;

  /// Fluxo de Sair aberto: nada do usuário que está saindo é enviado nem
  /// gravado do servidor até ele ficar ([resumeAfterLogout]) ou sair.
  bool _isLeaving = false;

  @override
  SyncState build() {
    // Voltou a conexão: atualiza o estado e tenta enviar.
    ref.listen(isOnlineProvider, (_, next) {
      final isOnline = next.value ?? false;
      state = state.copyWith(isOnline: isOnline);
      if (isOnline) unawaited(syncNow());
    });
    // Sessão revalidada (ex.: login após 401): retoma a fila.
    ref.listen(sessionControllerProvider.select((s) => s.canSync), (
      _,
      canSync,
    ) {
      if (canSync) unawaited(syncNow());
    });
    // Troca de usuário: erro, contagem e horário do anterior não aparecem para o novo.
    ref.listen(sessionControllerProvider.select((s) => s.user?.uuid), (_, _) {
      _isLeaving = false;
      state = SyncState(
        isOnline: state.isOnline,
        isSyncing: state.isSyncing,
        pendingCount: state.pendingCount,
        attentionCount: state.attentionCount,
      );
      unawaited(refreshPendingCount());
    });
    // Pedido, cliente ou produto salvo no aparelho: recontar e enviar sem
    // esperar a UI pedir.
    for (final changes in [
      ref.watch(ordersRepositoryProvider).localChanges,
      ref.watch(customersRepositoryProvider).localChanges,
      ref.watch(productsRepositoryProvider).localChanges,
    ]) {
      final subscription = changes.listen((_) => unawaited(_onLocalChange()));
      ref.onDispose(subscription.cancel);
    }

    unawaited(Future.microtask(refreshPendingCount));
    final isOnline = ref.read(isOnlineProvider).value ?? false;
    if (isOnline) unawaited(Future.microtask(syncNow));
    return SyncState(isOnline: isOnline);
  }

  /// "Sincronizar agora". Chamadas durante um envio do mesmo usuário esperam
  /// o mesmo envio; envio de outro usuário para sozinho e o novo vem depois.
  Future<void> syncNow() {
    final owner = ref.read(sessionControllerProvider).user?.uuid;
    final previous = _running;
    if (previous != null && _runningOwner == owner) return previous;
    _runningOwner = owner;
    late final Future<void> run;
    run = (previous == null ? _run() : previous.then((_) => _run()))
        .whenComplete(() {
          if (identical(_running, run)) _running = null;
        });
    return _running = run;
  }

  /// Início do Sair: para a fila e espera o envio em andamento terminar.
  Future<void> pauseForLogout() async {
    _isLeaving = true;
    await _running;
  }

  /// Usuário desistiu de sair: libera e envia o que ficou (se online).
  Future<void> resumeAfterLogout() {
    _isLeaving = false;
    return syncNow();
  }

  /// Sessão ainda é de [userUuid], com sync liberado e fora do fluxo de Sair.
  bool isSessionOf(String userUuid) {
    final session = ref.read(sessionControllerProvider);
    return !_isLeaving && session.canSync && session.user?.uuid == userUuid;
  }

  /// Atualização online deu certo: marca o horário se a sessão ainda é dele.
  void markSynced(String userUuid) {
    if (!isSessionOf(userUuid)) return;
    state = state.copyWith(lastSyncedAt: DateTime.now());
  }

  /// Reconta pedidos, clientes e produtos nas filas do usuário logado:
  /// aguardando envio e em Erro/Conflito.
  Future<void> refreshPendingCount() async {
    final user = ref.read(sessionControllerProvider).user;
    if (user == null) {
      state = state.copyWith(pendingCount: 0, attentionCount: 0);
      return;
    }
    Future<int> count(SyncStatus status) async =>
        await ref
            .read(syncQueueDaoProvider)
            .countPendingOrders(user.uuid, status: status) +
        await ref
            .read(catalogSyncQueueDaoProvider)
            .countPending(user.uuid, status: status);
    final pending = await count(SyncStatus.pending);
    final attention = await count(SyncStatus.conflict);
    state = state.copyWith(pendingCount: pending, attentionCount: attention);
  }

  /// Se um envio já está rodando ele pode ter passado do item novo: espera
  /// terminar e dispara outro (syncNow sai cedo se offline ou sem sessão).
  Future<void> _onLocalChange() async {
    await refreshPendingCount();
    await _running;
    await syncNow();
  }

  /// Um envio completo da fila; erro vira [SyncState.lastError].
  Future<void> _run() async {
    final user = ref.read(sessionControllerProvider).user;
    if (!state.isOnline || user == null || !isSessionOf(user.uuid)) return;

    _setSyncing(isSyncing: true);
    String? error;
    try {
      await ref
          .read(syncServiceProvider)
          .run(
            user.uuid,
            canContinue: () => isSessionOf(user.uuid),
            onSent: refreshPendingCount,
          );
    } on ApiException catch (failure) {
      error = ApiFieldNames.translate(failure.message);
    } catch (_) {
      // Falha local (ex.: banco): a mensagem técnica não vai para a tela.
      error = unexpectedErrorMessage;
    } finally {
      // Erro e horário do envio de quem saiu não vão para o novo usuário.
      final isSameSession = isSessionOf(user.uuid);
      _setSyncing(
        isSyncing: false,
        lastError: isSameSession ? error : null,
        lastSyncedAt: isSameSession && error == null ? DateTime.now() : null,
      );
    }
  }

  /// Troca isSyncing/lastError (e o horário, se veio), preservando o resto.
  void _setSyncing({
    required bool isSyncing,
    String? lastError,
    DateTime? lastSyncedAt,
  }) {
    state = state.copyWith(
      isSyncing: isSyncing,
      lastError: lastError,
      shouldClearError: lastError == null,
      lastSyncedAt: lastSyncedAt,
    );
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
