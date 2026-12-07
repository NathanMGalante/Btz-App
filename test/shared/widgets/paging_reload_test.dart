import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';

void main() {
  test('reload com 1ª página em voo termina com a lista', () async {
    final pending = <Completer<List<int>>>[];
    final controller = PagingController<int, int>(
      getNextPageKey: AppPagedList.nextPageKey,
      fetchPage: (page) {
        final completer = Completer<List<int>>();
        pending.add(completer);
        return completer.future;
      },
    );
    addTearDown(controller.dispose);

    controller.fetchNextPage();
    controller.reload();
    expect(pending, hasLength(2));

    // A consulta descartada chega depois e é ignorada.
    pending[1].complete([2]);
    pending[0].complete([1]);
    await Future<void>.delayed(Duration.zero);

    expect(controller.value.isLoading, isFalse);
    expect(controller.value.pages, [
      [2],
    ]);
  });
}
