import 'package:field_orders/shared/utils/formatters.dart';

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

  final int pendingCount;

  final int attentionCount;

  final DateTime? lastSyncedAt;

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
