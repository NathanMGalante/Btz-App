import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:material_ui/material_ui.dart';

typedef CompareEntry = ({String key, String value});

class CompareField {
  CompareField({
    required this.label,
    required String mine,
    required String server,
  }) : mine = [if (_isPresent(mine)) (key: '', value: mine)],
       server = [if (_isPresent(server)) (key: '', value: server)];

  const CompareField.items({
    required this.label,
    required this.mine,
    required this.server,
  });

  final String label;
  final List<CompareEntry> mine;
  final List<CompareEntry> server;

  static bool _isPresent(String value) => value.isNotEmpty && value != '—';

  List<_DiffLine> _linesOf(
    List<CompareEntry> own,
    List<CompareEntry> other,
    _Change missing,
  ) => [
    for (final entry in own)
      (
        change: switch (other.where((o) => o.key == entry.key).firstOrNull) {
          null => missing,
          final match when match.value == entry.value => _Change.same,
          _ => _Change.changed,
        },
        text: entry.key.isEmpty ? entry.value : '${entry.value} ${entry.key}',
      ),
  ];

  List<_DiffLine> get _mineLines => _linesOf(mine, server, _Change.added);

  List<_DiffLine> get _serverLines => _linesOf(server, mine, _Change.removed);
}

enum _Change { same, added, removed, changed }

typedef _DiffLine = ({_Change change, String text});

class VersionCompare extends StatelessWidget {
  const VersionCompare({
    required this.fields,
    required this.mineSubtitle,
    this.serverSubtitle,
    super.key,
  });

  final List<CompareField> fields;
  final String mineSubtitle;
  final String? serverSubtitle;

  static const _sideBySideMinWidth = 600.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final mine = _VersionCard(
      title: 'Sua versão',
      subtitle: mineSubtitle,
      values: [for (final f in fields) (f.label, f._mineLines)],
      borderColor: colors.brand,
    );
    final server = _VersionCard(
      title: 'Versão do servidor',
      subtitle: serverSubtitle,
      values: [for (final f in fields) (f.label, f._serverLines)],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,

      children: [
        const Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          children: [
            _ChangeTag(change: _Change.added, label: 'Adicionado'),
            _ChangeTag(change: _Change.removed, label: 'Removido'),
            _ChangeTag(change: _Change.changed, label: 'Alterado'),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth >= _sideBySideMinWidth
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: [
                      Expanded(child: mine),
                      Expanded(child: server),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [mine, server],
                ),
        ),
      ],
    );
  }
}

class VersionCompareActions extends StatelessWidget {
  const VersionCompareActions({
    required this.primary,
    required this.secondary,
    super.key,
  });

  final Widget primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth >= VersionCompare._sideBySideMinWidth
        ? Row(
            spacing: AppSpacing.md,
            children: [
              Expanded(child: secondary),
              Expanded(child: primary),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [primary, secondary],
          ),
  );
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.title,
    required this.subtitle,
    required this.values,
    this.borderColor,
  });

  final String title;
  final String? subtitle;

  final List<(String, List<_DiffLine>)> values;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      borderColor: borderColor,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            if (subtitle != null)
              Text(
                subtitle!,
                style: text.bodySmall?.copyWith(
                  color: context.appColors.inkMuted,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            for (final (label, lines) in values)
              _FieldRow(label: label, lines: lines),
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.lines});

  final String label;
  final List<_DiffLine> lines;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final isDifferent = lines.any((l) => l.change != _Change.same);
    return Semantics(
      label: isDifferent ? '$label diferente entre as versões' : null,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(
              label,
              style: text.labelMedium?.copyWith(color: colors.inkMuted),
            ),
            if (lines.isEmpty) Text('—', style: text.bodyMedium),
            for (final line in lines)
              _DiffText(change: line.change, text: line.text),
          ],
        ),
      ),
    );
  }
}

class _DiffText extends StatelessWidget {
  const _DiffText({required this.change, required this.text});

  final _Change change;
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    if (change == _Change.same) return Text(text, style: style);
    final (ink, soft) = _palette(context.appColors, change);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          ExcludeSemantics(
            child: Text(
              _sign(change),
              style: style?.copyWith(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Text(
              text,
              semanticsLabel: '${_name(change)}: $text',
              style: style?.copyWith(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangeTag extends StatelessWidget {
  const _ChangeTag({required this.change, required this.label});

  final _Change change;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (ink, soft) = _palette(context.appColors, change);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        '${_sign(change)} $label',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink),
      ),
    );
  }
}

(Color, Color) _palette(AppColors colors, _Change change) => switch (change) {
  _Change.added => (colors.success, colors.successSoft),
  _Change.removed => (colors.danger, colors.dangerSoft),
  _Change.changed => (colors.info, colors.infoSoft),
  _Change.same => (colors.ink, colors.surface),
};

String _sign(_Change change) => switch (change) {
  _Change.added => '+',
  _Change.removed => '−',
  _Change.changed => '~',
  _Change.same => '',
};

String _name(_Change change) => switch (change) {
  _Change.added => 'Adicionado',
  _Change.removed => 'Removido',
  _Change.changed => 'Alterado',
  _Change.same => 'Igual',
};
