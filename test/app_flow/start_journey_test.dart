import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/router.dart';
import 'package:expense_tracker/ui_kit/components/lists/app_list_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'real_app.dart';

/// The first start, adding an expense in a few taps, and the settings.
void main() {
  String here() => AppRouter.router.state.uri.path;
  Object? saved(String key) => sl<SharedPreferences>().get(key);

  group('the first start', () {
    setUp(() => startRealApp(prefs: {}));

    testWidgets('choosing a currency, then skipping', (tester) async {
      await openApp(tester, '/setup');
      expect(find.text('Explore Demo Mode'), findsOneWidget);
      await tester.tapOn(find.textContaining('Currency: '));
      await tester.tapOn(find.textContaining('India ('));
      expect(saved(PrefKeys.selectedCountryCode), 'IN');
      await tester.tapOn('Skip for Now');
      expect(here(), '/dashboard');
      expect(saved(PrefKeys.setupSkipped), true);
      await closeApp(tester);
    });

    testWidgets('looking around with example data', (tester) async {
      await openApp(tester, '/setup');
      await tester.tapOn('Explore Demo Mode');
      expect(here(), '/dashboard');
      expect(find.textContaining('Demo'), findsWidgets);
      await closeApp(tester);
    });
  });

  group('once set up', () {
    setUp(startRealApp);

    testWidgets('an expense in a few taps', (tester) async {
      await openApp(tester, '/add-expense-wizard', size: const Size(412, 915));
      for (final key in ['4', '2', '.', '5', '9']) {
        await tester.tap(find.text(key).hitTestable().last);
        await tester.pump();
      }
      // A floating button used to lie on this key.
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await settle(tester);
      expect(find.text('42.5'), findsOneWidget);
      await tester.tapOn('Next');
      await tester.fill('Description', 'Concert snacks');
      await tester.tapOn('Food');
      await tester.fill('Notes (Optional)', 'Shared with Sam');
      await tester.tapOn('SAVE');
      final snack = sl<Box<ExpenseModel>>().values.singleWhere(
        (e) => e.title == 'Concert snacks',
      );
      expect((snack.amount, snack.categoryId), (42.5, 'food'));
      await closeApp(tester);
    });

    testWidgets('a lock with a PIN', (tester) async {
      await openApp(tester, '/settings', size: const Size(430, 3200));
      final lock = find.descendant(
        of: find.ancestor(
          of: find.text('App Lock'),
          matching: find.byType(AppListTile),
        ),
        matching: find.byType(CupertinoSwitch),
      );
      await tester.tapOn(lock);
      await tester.enterText(find.byType(TextField).last, '12');
      await tester.tapOn('Save');
      expect(await sl<SecureStorageService>().getPin(), isNull);
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.tapOn('Save');
      expect(await sl<SecureStorageService>().getPin(), '1234');
      expect(await sl<SecureStorageService>().isBiometricEnabled(), isTrue);

      await tester.tapOn('Change PIN');
      await tester.enterText(find.byType(TextField).last, '4321');
      await tester.tapOn('Save');
      expect(await sl<SecureStorageService>().getPin(), '4321');
      await tester.tapOn(lock);
      expect(await sl<SecureStorageService>().isBiometricEnabled(), isFalse);
      await closeApp(tester);
    });

    testWidgets('looks, brightness and currency', (tester) async {
      await openApp(tester, '/settings', size: const Size(430, 3200));
      await tester.tapOn('Mint');
      final palette = saved(PrefKeys.paletteIdentifier);
      await tester.tapOn('Coral Pop');
      expect(saved(PrefKeys.paletteIdentifier), isNot(palette));
      await tester.tapOn(find.byTooltip('Select Brightness Mode'));
      await tester.tapOn('Dark');
      expect(saved(PrefKeys.themeMode), 'dark');
      await tester.tapOn(find.byTooltip('Select UI Mode'));
      await tester.tapOn('Quantum (classic)');
      expect(saved(PrefKeys.uiMode), 'quantum');

      await tester.tapOn('Clear All Data');
      expect(find.text('Confirm Clear All Data'), findsOneWidget);
      await tester.tapOn('Cancel');
      expect(sl<Box<ExpenseModel>>().isEmpty, isFalse);
      await closeApp(tester);
    });

    testWidgets('clearing all data leaves the settings open', (tester) async {
      await openApp(tester, '/settings', size: const Size(430, 3200));
      await tester.tapOn('Clear All Data');
      await tester.tapOn('Clear Data');
      expect(sl<Box<ExpenseModel>>().isEmpty, isTrue);
      expect(find.text('Confirm Clear All Data'), findsNothing);
      expect(find.text('Data Management'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('restoring a backup leaves the settings open', (tester) async {
      await openApp(tester, '/settings', size: const Size(430, 3200));
      await tester.tapOn('Restore Data');
      await tester.tapOn('Restore');
      expect(find.text('Data Management'), findsOneWidget);
      await closeApp(tester);
    });
  });
}
