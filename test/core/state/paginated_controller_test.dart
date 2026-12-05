import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rastgari_javid/core/state/paginated_controller.dart';

PaginatedController<int> _controller(PageFetcher<int> fetch) {
  return PaginatedController<int>(fetchPage: fetch, idOf: (item) => item);
}

void main() {
  test('refresh loads the first page', () async {
    final controller = _controller((cursor) async {
      expect(cursor, isNull);
      return const PageResult<int>(
        items: [1, 2],
        hasMore: true,
        nextCursor: 'c1',
      );
    });

    await controller.refresh();

    expect(controller.items, [1, 2]);
    expect(controller.hasMore, isTrue);
    expect(controller.isLoading, isFalse);
    expect(controller.error, isNull);
  });

  test('loadMore appends items and removes duplicates', () async {
    final controller = _controller((cursor) async {
      if (cursor == null) {
        return const PageResult<int>(
          items: [1, 2],
          hasMore: true,
          nextCursor: 'c1',
        );
      }
      expect(cursor, 'c1');
      return const PageResult<int>(items: [2, 3], hasMore: false);
    });

    await controller.refresh();
    await controller.loadMore();

    expect(controller.items, [1, 2, 3]);
    expect(controller.hasMore, isFalse);
  });

  test('loadMore does nothing when there is no next page', () async {
    var calls = 0;
    final controller = _controller((cursor) async {
      calls++;
      return const PageResult<int>(items: [1], hasMore: false);
    });

    await controller.refresh();
    await controller.loadMore();

    expect(calls, 1);
  });

  test('stale refresh responses are ignored', () async {
    final first = Completer<PageResult<int>>();
    final second = Completer<PageResult<int>>();
    var call = 0;

    final controller = _controller((cursor) {
      call++;
      return call == 1 ? first.future : second.future;
    });

    final firstRun = controller.refresh();
    final secondRun = controller.refresh();

    second.complete(const PageResult<int>(items: [2], hasMore: false));
    await secondRun;

    first.complete(const PageResult<int>(items: [1], hasMore: false));
    await firstRun;

    expect(controller.items, [2]);
  });

  test('a cursor that does not advance stops loading with an error', () async {
    final controller = _controller((cursor) async {
      if (cursor == null) {
        return const PageResult<int>(
          items: [1],
          hasMore: true,
          nextCursor: 'same',
        );
      }
      return const PageResult<int>(
        items: [2],
        hasMore: true,
        nextCursor: 'same',
      );
    });

    await controller.refresh();
    await controller.loadMore();

    expect(controller.items, [1]);
    expect(controller.loadMoreError, isNotNull);
  });

  test('refresh failure exposes a readable error and clears items', () async {
    final controller = _controller((cursor) async {
      throw Exception('boom');
    });

    await controller.refresh();

    expect(controller.items, isEmpty);
    expect(controller.error, 'boom');
  });

  test('clear cancels a pending load more', () async {
    final pending = Completer<PageResult<int>>();
    var call = 0;

    final controller = _controller((cursor) {
      call++;
      if (call == 1) {
        return Future.value(
          const PageResult<int>(items: [1], hasMore: true, nextCursor: 'c1'),
        );
      }
      return pending.future;
    });

    await controller.refresh();
    final loading = controller.loadMore();

    controller.clear();
    pending.complete(const PageResult<int>(items: [2], hasMore: false));
    await loading;

    expect(controller.items, isEmpty);
    expect(controller.isLoadingMore, isFalse);
    expect(controller.hasMore, isFalse);
  });
}
