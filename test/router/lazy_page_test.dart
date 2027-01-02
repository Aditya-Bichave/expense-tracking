import 'package:expense_tracker/router/lazy_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a page that fails to download can be tried again', (
    tester,
  ) async {
    var tries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LazyPage(
          load: () => Future.delayed(
            const Duration(seconds: 1),
            () => ++tries == 1 ? throw Exception('offline') : null,
          ),
          builder: (_) => const Text('The page'),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('The page'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('The page'), findsOneWidget);
    expect(tries, 2);
  });
}
