import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/pages/customer_form_page.dart';
import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/modules/home/home_tab_controller.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/utils/phone_input_formatter.dart';
import 'package:field_orders/shared/widgets/info_row.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';
import 'package:field_orders/shared/widgets/section_box.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';
import 'package:field_orders/shared/widgets/version_compare.dart';

class CustomerDetailPage extends ConsumerStatefulWidget {
  const CustomerDetailPage({required this.customer, this.onSaved, super.key});

  final Customer customer;

  final VoidCallback? onSaved;

  @override
  ConsumerState<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends ConsumerState<CustomerDetailPage> {
  late Customer _customer = widget.customer;

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<Customer>(
      MaterialPageRoute(builder: (_) => CustomerFormPage(customer: _customer)),
    );
    if (updated == null || !mounted) return;
    await _reload(updated);
    if (!mounted) return;
    ref
        .read(ordersControllerProvider.notifier)
        .refreshSelectedCustomer(updated);
    widget.onSaved?.call();
  }

  Future<void> _reload(Customer customer) async {
    final saved =
        await ref
            .read(customersRepositoryProvider)
            .findByUuid(customer.uuid, document: customer.document) ??
        customer;
    if (mounted) setState(() => _customer = saved);
  }

  bool _isUsingServer = false;

  Future<void> _useServer() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isUsingServer = true);
    try {
      await ref.read(customersRepositoryProvider).useServerVersion(_customer);
      await _reload(_customer);
      widget.onSaved?.call();
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Não foi possível usar o cliente do servidor.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isUsingServer = false);
    }
  }

  Future<void> _viewOrders() async {
    final orders = ref.read(ordersControllerProvider.notifier);
    ref.read(homeTabProvider.notifier).select(HomeTab.orders);
    Navigator.of(context).pop();
    await orders.selectCustomer(_customer);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if ((wasSyncing ?? false) && !isSyncing) unawaited(_reload(_customer));
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cliente'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton.filledTonal(
              tooltip: 'Editar cliente',
              onPressed: () => unawaited(_edit()),
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SyncStatusChip(
              status: _customer.syncStatus,
              showLabel: true,
              isSyncing: ref.watch(
                syncControllerProvider.select((sync) => sync.isSyncing),
              ),
            ),
          ),
          if (_customer.syncStatus == SyncStatus.rejected) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Erro: ${_customer.conflictReason ?? ''}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.appColors.danger),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: () => unawaited(_edit()),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Corrigir'),
            ),
          ],
          if (_customer.serverSnapshot case final server?
              when _customer.syncStatus == SyncStatus.conflict) ...[
            const SizedBox(height: AppSpacing.md),
            if (_customer.conflictReason != null) ...[
              NoticeBanner(
                type: NoticeType.warning,
                message: _customer.conflictReason!,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(
              'O servidor já tem o cliente abaixo. Use o do servidor (os '
              'pedidos passam a usar o cadastro existente) ou edite o seu e '
              'reenvie.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            VersionCompare(
              mineSubtitle: 'Neste aparelho',
              fields: _compareFields(_customer, server),
            ),
            const SizedBox(height: AppSpacing.md),
            VersionCompareActions(
              secondary: OutlinedButton(
                onPressed: _isUsingServer
                    ? null
                    : () => unawaited(_useServer()),
                child: const Text('Usar o do servidor'),
              ),
              primary: FilledButton(
                onPressed: () => unawaited(_edit()),
                child: const Text('Editar e reenviar'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _CustomerInfo(customer: _customer),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: FilledButton.tonalIcon(
            onPressed: () => unawaited(_viewOrders()),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Ver pedidos'),
          ),
        ),
      ),
    );
  }
}

List<CompareField> _compareFields(Customer mine, Customer server) {
  String location(Customer customer) {
    final value = [customer.city, customer.state].whereType<String>().join('/');
    return value.isEmpty ? '—' : value;
  }

  return [
    CompareField(label: 'Razão social', mine: mine.name, server: server.name),
    CompareField(
      label: 'CNPJ',
      mine: Formatters.cnpj(mine.document),
      server: Formatters.cnpj(server.document),
    ),
    CompareField(
      label: 'Cidade/UF',
      mine: location(mine),
      server: location(server),
    ),
    CompareField(
      label: 'Telefone',
      mine: _phoneLabel(mine.phone),
      server: _phoneLabel(server.phone),
    ),
  ];
}

final _phoneFormatter = PhoneInputFormatter();

String _phoneLabel(String? phone) => phone == null || phone.isEmpty
    ? '—'
    : _phoneFormatter.mask(_phoneFormatter.normalize(phone));

class _CustomerInfo extends StatelessWidget {
  const _CustomerInfo({required this.customer});

  final Customer customer;

  static String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => word[0].toUpperCase())
      .join();

  static Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Copiado')));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final location = [
      customer.city,
      customer.state,
    ].whereType<String>().join('/');
    final phone = customer.phone ?? '';
    final cnpj = Formatters.cnpj(customer.document);
    final phoneLabel = _phoneLabel(customer.phone);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,

      children: [
        SectionBox(
          child: Row(
            spacing: AppSpacing.md,
            children: [
              CircleAvatar(
                backgroundColor: colors.brandSoft,
                foregroundColor: colors.brandText,
                child: Text(_initials(customer.name)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,

                  children: [
                    Text(customer.name, style: text.titleLarge),
                    InkWell(
                      onTap: () => unawaited(_copy(context, cnpj)),
                      child: Text(
                        cnpj,
                        semanticsLabel: 'CNPJ $cnpj, tocar para copiar',
                        style: AppTheme.code(colors.inkMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SectionBox.rows(
          title: 'Informações',
          rows: [
            InfoRow(
              label: 'Cidade/UF',
              value: location.isEmpty ? '—' : location,
            ),
            InfoRow(
              label: 'Telefone',
              value: phoneLabel,
              onTap: phone.isEmpty
                  ? null
                  : () => unawaited(_copy(context, phoneLabel)),
            ),
            InfoRow(
              label: 'Data de cadastro',
              value: Formatters.dateTime(customer.createdAt),
            ),
          ],
        ),
      ],
    );
  }
}
