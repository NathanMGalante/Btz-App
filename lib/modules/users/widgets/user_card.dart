import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:field_orders/shared/widgets/status_pill.dart';

/// Item da lista de usuários: nome, e-mail e papel.
class UserCard extends StatelessWidget {
  const UserCard({required this.user, super.key});

  final User user;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: AppCardHeader(
          icon: Icons.person_outline,
          title: user.name,
          subtitle: user.email,
          trailing: StatusPill(
            label: user.type.label,
            foreground: colors.brandText,
            background: colors.brandSoft,
          ),
        ),
      ),
    );
  }
}
