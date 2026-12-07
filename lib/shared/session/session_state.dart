import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/shared/session/session_status.dart';

/// Sessão atual: status, usuário logado e se o token já venceu.
class SessionState {
  const SessionState({required this.status, this.user, this.isExpired = false});

  final SessionStatus status;
  final User? user;
  final bool isExpired;

  /// Fila de sync só roda com token válido.
  bool get canSync => status == SessionStatus.authenticated;

  @override
  String toString() =>
      'SessionState(status: ${status.name}, user: $user, isExpired: $isExpired)';
}
