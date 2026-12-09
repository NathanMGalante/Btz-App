import 'dart:async';

import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/sync/sync_service.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SyncController extends Notifier<SyncState> {
  static const unexpectedErrorMessage =
      'Não foi possível sincronizar. Tente novamente.';

  Future<void>? _running;

  String? _runningOwner;

  bool _isLeaving = false;

  @override
  SyncState build() {
    ref.listen(isOnlineProvider, (_, next) {
      final isOnline = next.value ?? false;
      state = state.copyWith(isOnline: isOnline);
      if (isOnline) unawaited(syncNow());
    });

    ref.listen(sessionControllerProvider.select((s) => s.canSync), (
      _,
      canSync,
    ) {
      if (canSync) unawaited(syncNow());
    });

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

  Future<void> pauseForLogout() async {
    _isLeaving = true;
    await _running;
  }

  Future<void> resumeAfterLogout() {
    _isLeaving = false;
    return syncNow();
  }

  bool isSessionOf(String userUuid) {
    final session = ref.read(sessionControllerProvider);
    return !_isLeaving && session.canSync && session.user?.uuid == userUuid;
  }

  void markSynced(String userUuid) {
    if (!isSessionOf(userUuid)) return;
    state = state.copyWith(lastSyncedAt: DateTime.now());
  }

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

  Future<void> _onLocalChange() async {
    await refreshPendingCount();
    await _running;
    await syncNow();
  }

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
      error = unexpectedErrorMessage;
    } finally {
      final isSameSession = isSessionOf(user.uuid);
      await refreshPendingCount();
      _setSyncing(
        isSyncing: false,
        lastError: isSameSession ? error : null,
        lastSyncedAt: isSameSession && error == null ? DateTime.now() : null,
      );
    }
  }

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
