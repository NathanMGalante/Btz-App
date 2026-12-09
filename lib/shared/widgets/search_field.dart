import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

class SearchField extends StatefulWidget {
  const SearchField({
    required this.hint,
    required this.onChanged,
    super.key,
    this.pagingController,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final PagingController<int, Object?>? pagingController;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    if (value.length > Validators.searchMaxLength) {
      final text = value.substring(0, Validators.searchMaxLength);
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    widget.onChanged(_controller.text.trim());
  }

  bool get _isLoading =>
      widget.pagingController?.value.status == PagingStatus.loadingFirstPage;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context)
        .copyWith(inputDecorationTheme: const InputDecorationThemeData()),
    child: SearchBar(
      controller: _controller,
      onChanged: _onChanged,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      textInputAction: TextInputAction.search,
      hintText: widget.hint,
      leading: ListenableBuilder(
        listenable: Listenable.merge([widget.pagingController]),
        builder: (context, _) => _isLoading
            ? const SizedBox.square(
                dimension: AppSizes.icon,
                child: CircularProgressIndicator(
                  strokeWidth: AppSizes.progressStrokeSmall,
                  semanticsLabel: 'Buscando',
                ),
              )
            : const Icon(Icons.search),
      ),
    ),
  );
}
