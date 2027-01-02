import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/storage/hive_adapters.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/budgets/data/models/budget_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/categories/data/models/user_history_rule_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/group_expenses/data/models/group_expense_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/profile/data/models/profile_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_audit_log_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';
import 'package:expense_tracker/core/services/demo_mode_service.dart';
import 'package:expense_tracker/core/widgets/app_text_form_field.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
// ignore: unused_import, only loaded, never used
import 'package:expense_tracker/features/settings/presentation/pages/about_page.dart'
    deferred as later;
import 'package:expense_tracker/router.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Starts the real app on demo data: real blocs, repositories, router and
/// boxes. Only what lies outside the app is replaced: the boxes are in memory,
/// the plugins answer nothing and there is no network.
///
/// [signedInAs] is the id of who is signed in, and [server] may answer requests
/// that would otherwise fail for lack of a connection.
///
/// Call it in [setUp]: closing the app also closes its blocs.
Future<void> startRealApp({
  Map<String, Object> prefs = const {PrefKeys.setupSkipped: true},
  String? signedInAs,
  http.Response? Function(http.Request request)? server,
}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadRoboto();
  // The first page that loads later sets the clock for all others.
  await later.loadLibrary();
  // The demo entries are shared, and each may be in one open box only.
  for (final box in _boxes) {
    if (box.isOpen) await box.clear();
  }
  _boxes.clear();
  DemoModeService().exitDemoMode();
  await sl.reset();
  await Hive.close();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final channel in [
    'com.llfbandit.app_links/messages',
    'com.llfbandit.app_links/events',
    'dev.fluttercommunity.plus/connectivity_status',
    'plugins.flutter.io/local_auth',
  ]) {
    messenger.setMockMethodCallHandler(
      MethodChannel(channel),
      (_) async => null,
    );
  }
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/package_info'),
    (_) async => {
      'appName': 'Financial OS',
      'packageName': 'test',
      'version': '1.0.0',
      'buildNumber': '1',
      'buildSignature': '',
    },
  );
  // Assets are normally read in real time, which a test's clock does not wait
  // for. Answers kept from an earlier test belong to that test's clock.
  rootBundle.clear();
  final assets = Platform.environment['UNIT_TEST_ASSETS'];
  messenger.setMockMessageHandler('flutter/assets', (message) async {
    final name = Uri.decodeFull(utf8.decode(Uint8List.sublistView(message!)));
    final file = File('$assets/$name');
    return file.existsSync()
        ? ByteData.sublistView(file.readAsBytesSync())
        : null;
  });
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity'),
    (_) async => ['none'],
  );
  FlutterSecureStorage.setMockInitialValues({});
  SharedPreferences.setMockInitialValues(prefs);
  if (!Hive.isAdapterRegistered(ExpenseModelAdapter().typeId)) {
    HiveAdapters.registerAll();
  }

  Future<Box<T>> box<T>(String name) async {
    final box = await Hive.openBox<T>(name, bytes: Uint8List(0));
    _boxes.add(box);
    return box;
  }

  final client = SupabaseClient(
    'http://localhost:9',
    'test',
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
    httpClient: MockClient(
      (request) async =>
          server?.call(request) ??
          http.Response(
            jsonEncode({'message': 'offline'}),
            503,
            request: request,
          ),
    ),
  );
  if (signedInAs != null) {
    String part(Object json) => base64Url.encode(utf8.encode(jsonEncode(json)));
    final expires =
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/
        1000;
    await client.auth.recoverSession(
      jsonEncode({
        'access_token':
            '${part({'alg': 'HS256'})}.'
            '${part({'sub': signedInAs, 'exp': expires})}.${part('test')}',
        'token_type': 'bearer',
        'refresh_token': 'test',
        'expires_in': 86400,
        'expires_at': expires,
        'user': {
          'id': signedInAs,
          'aud': 'authenticated',
          'app_metadata': <String, Object>{},
          'user_metadata': <String, Object>{},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
  }
  sl.registerSingleton<SupabaseClient>(client);
  await initLocator(
    prefs: await SharedPreferences.getInstance(),
    secureStorageService: SecureStorageService(),
    expenseBox: await box<ExpenseModel>('expenseBox'),
    accountBox: await box<AssetAccountModel>('accountBox'),
    incomeBox: await box<IncomeModel>('incomeBox'),
    categoryBox: await box<CategoryModel>('categoryBox'),
    userHistoryBox: await box<UserHistoryRuleModel>('userHistoryBox'),
    budgetBox: await box<BudgetModel>('budgetBox'),
    goalBox: await box<GoalModel>('goalBox'),
    contributionBox: await box<GoalContributionModel>('contributionBox'),
    recurringRuleBox: await box<RecurringRuleModel>('recurringRuleBox'),
    recurringRuleAuditLogBox: await box<RecurringRuleAuditLogModel>(
      'recurringRuleAuditLogBox',
    ),
    outboxBox: await box<SyncMutationModel>('outboxBox'),
    groupBox: await box<GroupModel>('groupBox'),
    groupMemberBox: await box<GroupMemberModel>('groupMemberBox'),
    groupExpenseBox: await box<GroupExpenseModel>('groupExpenseBox'),
    profileBox: await box<ProfileModel>('profileBox'),
  );
  await _fillWithDemoData();
}

/// The font tests use by default is far wider than a real one, which makes
/// rows overflow that fit on a phone.
Future<void> _loadRoboto() async {
  if (_fontLoaded) return;
  _fontLoaded = true;
  final fonts = Directory(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
  );
  // The names differ in case between systems.
  final files = {
    for (final file in fonts.listSync().whereType<File>())
      file.uri.pathSegments.last.toLowerCase(): file,
  };
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(files['$name.ttf']!.readAsBytesSync());
  final loaders = [
    FontLoader('Roboto')
      ..addFont(read('roboto-regular'))
      ..addFont(read('roboto-bold')),
    // The themes name their fonts like this. They are about as wide.
    for (final family in [
      'Inter',
      'PlusJakartaSans',
      'Quicksand',
      'RobotoMono',
      'BricolageGrotesque',
    ])
      for (final weight in ['regular', '500', '600', '700', '800', '900'])
        FontLoader('${family}_$weight')..addFont(
          read(weight == 'regular' ? 'roboto-regular' : 'roboto-bold'),
        ),
  ];
  await Future.wait([for (final loader in loaders) loader.load()]);
}

var _fontLoaded = false;
final _boxes = <Box<dynamic>>[];

Future<void> _fillWithDemoData() async {
  Future<void> fill<T>(List<T> values, String Function(T) id) async {
    final box = sl<Box<T>>();
    await box.clear();
    await box.putAll({for (final value in values) id(value): value});
  }

  await fill(DemoData.sampleExpenses, (v) => v.id);
  await fill(DemoData.sampleIncomes, (v) => v.id);
  await fill(DemoData.sampleAccounts, (v) => v.id);
  await fill(DemoData.sampleBudgets, (v) => v.id);
  await fill(DemoData.sampleGoals, (v) => v.id);
  await fill(DemoData.sampleContributions, (v) => v.id);
  await fill(DemoData.sampleRecurringRules, (v) => v.id);
}

/// Shows the app at [location]. The window is a tall phone, so that forms and
/// lists fit without scrolling.
Future<void> openApp(
  WidgetTester tester,
  String location, {
  Object? extra,
  Size size = const Size(430, 2400),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The router lives as long as the process and hears only the first test.
  final changes = sl<SettingsBloc>().stream.listen(
    (_) => AppRouter.router.refresh(),
  );
  addTearDown(changes.cancel);
  // For the same reason it still shows the page, and the list filters, that the
  // test before this one ended on.
  AppRouter.router.go(RouteNames.dashboard);
  await tester.pumpWidget(App(key: UniqueKey()));
  await settle(tester);
  AppRouter.router.go(location, extra: extra);
  await settle(tester);
}

/// From here on, everything that reads or writes stored data fails, as on a
/// phone with a full or broken disk.
Future<void> breakStorage() async {
  for (final box in _boxes) {
    // The example entries are shared, and go into the next test's box.
    for (final entry in box.values.whereType<HiveObject>().toList()) {
      if (entry.isInBox) await entry.delete();
    }
    await box.close();
  }
}

/// Some screens have animations that never end, so this does not wait for all
/// of them as `pumpAndSettle` would.
Future<void> settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 120));
    // Files and cancelled streams finish outside the clock of the test.
    await tester.runAsync(() => Future.delayed(Duration.zero));
  }
}

/// Lets timers that are still running end before the test does.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

extension AppActions on WidgetTester {
  /// Types into the field with this [label].
  Future<void> fill(String label, String text) async {
    var field = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.labelText == label || w.decoration?.hintText == label),
    );
    if (field.evaluate().isEmpty) {
      field = find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w is AppTextField && w.label == label ||
              w is AppTextFormField && w.labelText == label,
        ),
        matching: find.byType(TextField),
      );
    }
    if (field.evaluate().isEmpty) {
      fail('No field "$label" on: $screenText');
    }
    await enterText(field.first, text);
    await pump();
  }

  /// Taps what [target] stands for: a text, an icon, a key or a finder.
  Future<void> tapOn(Object target) async {
    final finder = switch (target) {
      final Finder f => f,
      final String text => find.text(text),
      final IconData icon => find.byIcon(icon),
      final Key key => find.byKey(key),
      _ => throw ArgumentError.value(target),
    };
    if (finder.evaluate().isEmpty) {
      fail('Nothing to press for $target on: $screenText');
    }
    // Scrolling to what is there already can turn a page sideways.
    if (finder.last.hitTestable().evaluate().isEmpty) {
      await ensureVisible(finder.last);
      await pump();
    }
    await tap(finder.last);
    await settle(this);
  }

  /// What is on the screen, for finding out what a test should look for.
  String get screenText => [
    for (final element in find.byType(RichText).evaluate())
      (element.widget as RichText).text.toPlainText(),
  ].where((text) => text.trim().length > 1).join(' | ');

  /// Goes to [location] as a link would.
  Future<void> go(String location) async {
    AppRouter.router.go(location);
    await settle(this);
  }
}
