import 'package:field_orders/shared/utils/formatters.dart';

/// O que a UI mostra do sync: conexão, envio em andamento, último erro e
/// quantos itens (pedidos, clientes, produtos) ainda esperam envio, quantos
/// precisam de atenção (Erro/Conflito) e quando o último envio deu certo.
class SyncState {
  const SyncState({
    this.isOnline = false,
    this.isSyncing = false,
    this.lastError,
    this.pendingCount = 0,
    this.attentionCount = 0,
    this.lastSyncedAt,
  });

  final bool isOnline;
  final bool isSyncing;
  final String? lastError;

  /// Itens na fila com registro `pending`: o próximo envio tenta mandar.
  final int pendingCount;

  /// Itens em Erro/Conflito (`conflict`): o envio pula até o usuário resolver.
  final int attentionCount;

  /// Último sucesso com o servidor do usuário logado (envio da fila sem erro
  /// ou atualização da lista de pedidos); só em memória.
  final DateTime? lastSyncedAt;

  /// `Atualizado em: 05/12/2026 14:30`; nunca atualizado → `null`.
  String? get lastSyncedLabel => switch (lastSyncedAt) {
    final at? => 'Atualizado em: ${Formatters.dateTime(at)}',
    null => null,
  };

  SyncState copyWith({
    bool? isOnline,
    bool? isSyncing,
    String? lastError,
    bool shouldClearError = false,
    int? pendingCount,
    int? attentionCount,
    DateTime? lastSyncedAt,
  }) => SyncState(
    isOnline: isOnline ?? this.isOnline,
    isSyncing: isSyncing ?? this.isSyncing,
    lastError: shouldClearError ? null : lastError ?? this.lastError,
    pendingCount: pendingCount ?? this.pendingCount,
    attentionCount: attentionCount ?? this.attentionCount,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
  );

  @override
  String toString() =>
      'SyncState(isOnline: $isOnline, isSyncing: $isSyncing, '
      'lastError: $lastError, pendingCount: $pendingCount, '
      'attentionCount: $attentionCount, '
      'lastSyncedAt: $lastSyncedAt)';
}
