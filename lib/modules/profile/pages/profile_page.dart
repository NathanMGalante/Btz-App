import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/modules/profile/profile_controller.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/providers/theme_mode_controller.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

/// Dados do usuário, tema, biometria, usuários (admin) e sair.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  /// Fluxo de sair em andamento: segundo toque não abre outro.
  bool _isLeaving = false;

  /// Voltar ao app (ex.: depois de cadastrar digital) reavalia a biometria.
  late final AppLifecycleListener _lifecycle;

  /// Aba visível no [IndexedStack] da Home; `null` antes da 1ª leitura.
  bool? _wasVisible;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshBiometric);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Abrir a aba do Perfil também reavalia; fora do build para não mexer em
    // provider enquanto a árvore monta.
    final isVisible = Visibility.of(context);
    if (_wasVisible == false && isVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshBiometric());
    }
    _wasVisible = isVisible;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refreshBiometric() {
    if (mounted) ref.invalidate(biometricAvailabilityProvider);
  }

  @override
  Widget build(BuildContext context) {
    final isBiometricEnabled =
        ref.watch(profileControllerProvider).value ?? false;
    final controller = ref.read(profileControllerProvider.notifier);
    final user = ref.watch(sessionControllerProvider).user;
    final themeMode = ref.watch(themeModeProvider);
    final isBiometricAvailable =
        ref.watch(biometricAvailabilityProvider).value ?? false;
    final isOnline = ref.watch(isOnlineProvider).value ?? false;
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        children: [
          if (user != null)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: colors.brandSoft,
                foregroundColor: colors.brandText,
                child: const Icon(Icons.person),
              ),
              title: Text(
                user.name,
                style: text.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                user.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Chip(label: Text(user.type.label)),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text('Tema', style: text.titleMedium),
          ),
          // Sistema / Claro / Escuro, salvo por usuário.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('Sistema'),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Claro'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Escuro'),
                ),
              ],
              selected: {themeMode},
              onSelectionChanged: (selection) =>
                  unawaited(controller.setThemeMode(selection.first)),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          // Só aparece com biometria pronta no aparelho.
          if (isBiometricAvailable)
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Entrar com biometria'),
              value: isBiometricEnabled,
              onChanged: (isEnabled) =>
                  unawaited(controller.setBiometric(isEnabled)),
            ),
          // GET /candidate/users é só para admin.
          if (user?.isAdmin ?? false)
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: const Text('Usuários do app'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.users),
            ),
          if (ref.watch(syncControllerProvider).lastSyncedLabel
              case final label?)
            ListTile(leading: const Icon(Icons.sync), title: Text(label)),
          const Divider(),
          ListTile(
            enabled: !_isLeaving,
            leading: Icon(Icons.logout, color: colors.danger),
            title: Text('Sair', style: TextStyle(color: colors.danger)),
            // Offline o sync não roda: só o spinner.
            subtitle: Text(
              _isLeaving && isOnline
                  ? 'Sincronizando…'
                  : 'Pedidos pendentes são enviados antes de sair.',
            ),
            trailing: _isLeaving
                ? const SizedBox.square(
                    dimension: AppSizes.icon,
                    child: CircularProgressIndicator(
                      strokeWidth: AppSizes.progressStrokeSmall,
                    ),
                  )
                : null,
            onTap: () => unawaited(_leave()),
          ),
        ],
      ),
    );
  }

  /// Sincroniza; sem pendência confirma e apaga os dados do usuário; com
  /// pendência deixa escolher entre ficar, manter ou descartar.
  Future<void> _leave() async {
    if (_isLeaving) return;
    final controller = ref.read(profileControllerProvider.notifier);
    // Tela fechada descarta o [controller] (autoDispose); o auth continua vivo.
    final auth = ref.read(authControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isLeaving = true);
    try {
      final pendingCount = await controller.prepareLogout();
      // Tela fechou com o sync pausado: volta a enviar.
      if (!mounted) return await auth.cancelLogout();
      setState(() => _isLeaving = false);
      final mode = pendingCount == 0
          ? await _confirmWipe()
          : await _choosePendingMode(pendingCount);
      if (!mounted) return await auth.cancelLogout();
      // Ficou ("Ficar e sincronizar" ou Cancelar): o sync volta a enviar.
      if (mode == null) return await controller.cancelLogout();
      setState(() => _isLeaving = true);
      await controller.logout(mode);
    } catch (_) {
      // Banco ou sync: o botão não pode ficar travado; a sessão continua.
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Não foi possível sair. Tente novamente.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  Future<LogoutMode?> _confirmWipe() => showDialog<LogoutMode>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sair do app?'),
      content: const Text(
        'Os dados deste usuário serão removidos do aparelho.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(LogoutMode.wipe),
          child: const Text('Sair'),
        ),
      ],
    ),
  );

  Future<LogoutMode?> _choosePendingMode(int pendingCount) async {
    final mode = await showDialog<LogoutMode>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          pendingCount == 1
              ? '1 pedido não foi enviado'
              : '$pendingCount pedidos não foram enviados',
        ),
        content: const Text(
          'Se mantiver, eles serão enviados quando você entrar novamente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ficar e sincronizar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(LogoutMode.keepPending),
            child: const Text('Sair e manter pendências'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.appColors.danger,
            ),
            onPressed: () => Navigator.of(context).pop(LogoutMode.wipe),
            child: const Text('Descartar e sair'),
          ),
        ],
      ),
    );
    if (mode != LogoutMode.wipe || !mounted) return mode;
    return await _confirmDiscard(pendingCount) ? LogoutMode.wipe : null;
  }

  /// Confirmação extra: descartar perde os pedidos de vez.
  Future<bool> _confirmDiscard(int pendingCount) async {
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descartar pedidos?'),
        content: Text(
          pendingCount == 1
              ? 'O pedido não enviado será apagado e não poderá ser recuperado.'
              : 'Os $pendingCount pedidos não enviados serão apagados e não '
                    'poderão ser recuperados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.appColors.danger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Descartar e sair'),
          ),
        ],
      ),
    );
    return isConfirmed ?? false;
  }
}
