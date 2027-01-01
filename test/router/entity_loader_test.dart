import 'package:dartz/dartz.dart' show Either, Left, Right;
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/router/entity_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Item = ({String id, String name});

void main() {
  late List<String> loaded;

  Future<void> pump(
    WidgetTester tester, {
    Object? extra,
    Either<Failure, _Item?> answer = const Right((id: 'a', name: 'stored')),
  }) async {
    loaded = [];
    await tester.pumpWidget(
      MaterialApp(
        home: EntityLoader<_Item>(
          id: 'a',
          extra: extra,
          idOf: (item) => item.id,
          load: (id) async {
            loaded.add(id);
            return answer;
          },
          builder: (item) => Text('Edit ${item.name}'),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('uses the record handed over by navigation', (tester) async {
    await pump(tester, extra: (id: 'a', name: 'passed'));

    expect(find.text('Edit passed'), findsOneWidget);
    expect(loaded, isEmpty);
  });

  testWidgets('loads the record after a refresh or from a link', (
    tester,
  ) async {
    await pump(tester);

    expect(loaded, ['a']);
    expect(find.text('Edit stored'), findsOneWidget);
  });

  testWidgets('does not use a record with another id', (tester) async {
    await pump(tester, extra: (id: 'b', name: 'wrong'));

    expect(find.text('Edit stored'), findsOneWidget);
  });

  testWidgets('says so when the record does not exist', (tester) async {
    await pump(tester, answer: const Right(null));
    expect(find.text('This item could not be found.'), findsOneWidget);
  });

  testWidgets('says so when loading fails', (tester) async {
    await pump(tester, answer: const Left(CacheFailure('broken')));
    expect(find.text('This item could not be found.'), findsOneWidget);
  });
}
