import 'dart:convert';
import 'package:expense_tracker/features/categories/data/datasources/category_predefined_data_source.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AssetExpenseCategoryDataSource', () {
    late AssetExpenseCategoryDataSource dataSource;

    setUp(() {
      dataSource = AssetExpenseCategoryDataSource();
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', null);
    });

    test('getPredefinedCategories loads categories from asset', () async {
      // Corrected json keys to match CategoryModel
      const jsonContent =
          '[{"id": "1", "name": "Food", "iconName": "food", "colorHex": "#FFFFFF", "typeIndex": 0, "isCustom": false}]';

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            return ByteData.view(
              Uint8List.fromList(utf8.encode(jsonContent)).buffer,
            );
          });

      final result = await dataSource.getPredefinedCategories();

      expect(result.length, 1);
      expect(result.first.name, 'Food');
      expect(result.first.typeIndex, 0);
    });
  });

  group('AssetIncomeCategoryDataSource', () {
    late AssetIncomeCategoryDataSource dataSource;

    setUp(() {
      dataSource = AssetIncomeCategoryDataSource();
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', null);
    });

    test('getPredefinedCategories loads categories from asset', () async {
      // Corrected json keys to match CategoryModel
      const jsonContent =
          '[{"id": "2", "name": "Salary", "iconName": "money", "colorHex": "#000000", "typeIndex": 1, "isCustom": false}]';

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            return ByteData.view(
              Uint8List.fromList(utf8.encode(jsonContent)).buffer,
            );
          });

      final result = await dataSource.getPredefinedCategories();

      expect(result.length, 1);
      expect(result.first.name, 'Salary');
      expect(result.first.typeIndex, 1);
    });
  });

  for (final (name, create) in [
    ('expense', AssetExpenseCategoryDataSource.new),
    ('income', AssetIncomeCategoryDataSource.new),
  ]) {
    group('a faulty list of $name categories', () {
      void answer(String? text) => TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .setMockMessageHandler(
            'flutter/assets',
            (_) async => text == null
                ? null
                : ByteData.sublistView(Uint8List.fromList(utf8.encode(text))),
          );

      setUp(rootBundle.clear);
      tearDown(() {
        rootBundle.clear();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler('flutter/assets', null);
      });

      test('that is no JSON is reported', () {
        answer('not json');
        expect(
          create().getPredefinedCategories(),
          throwsA(
            isA<CacheFailure>().having(
              (f) => f.message,
              'message',
              contains('Invalid format'),
            ),
          ),
        );
      });

      test('that is missing is reported', () {
        answer(null);
        expect(
          create().getPredefinedCategories(),
          throwsA(isA<CacheFailure>()),
        );
      });

      test('with a custom category in it loses only that one', () async {
        String item(String id, bool custom) =>
            '{"id":"$id","name":"$id","iconName":"food",'
            '"colorHex":"#FFFFFF","typeIndex":0,"isCustom":$custom}';
        answer('[${item('a', false)},${item('b', true)}]');
        final source = create();
        final first = await source.getPredefinedCategories();
        expect(first.map((c) => c.id), ['a']);
        answer(null);
        expect(await source.getPredefinedCategories(), same(first));
      });
    });
  }
}
