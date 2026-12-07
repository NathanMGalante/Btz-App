
enum SyncStatus {
  synced('Sincronizado'),
  pending('Pendente'),

  conflict('Conflito'),

  rejected('Erro');

  const SyncStatus(this.label);

  final String label;

  /// Lê a coluna `sync_status` com o snapshot e o motivo da linha.
  // shortcut: o CHECK da coluna só aceita synced/pending/conflict; "Erro" é
  // `conflict` + motivo e sem snapshot. Migrar quando outra migration
  // reconstruir orders/customers/products: gravar 'rejected' direto.
  static SyncStatus fromColumns(
    String? status, {
    Object? serverSnapshot,
    Object? conflictReason,
  }) {
    final parsed = values.byName(status ?? synced.name);
    return parsed == conflict &&
            serverSnapshot == null &&
            conflictReason != null
        ? rejected
        : parsed;
  }
}
