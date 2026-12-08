enum SyncStatus {
  synced('Sincronizado'),
  pending('Pendente'),
  conflict('Conflito'),
  rejected('Erro');

  const SyncStatus(this.label);

  final String label;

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
