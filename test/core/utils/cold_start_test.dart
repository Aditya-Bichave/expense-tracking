import 'dart:io';

import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/utils/app_initializer.dart';
import 'package:expense_tracker/core/utils/e2e_bootstrap.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late Directory folder;

  Future<void> start() {
    sl.registerSingleton(
      SupabaseClient(
        'http://localhost:9',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );
    return AppInitializer.openLocalData();
  }

  Future<void> stop() async {
    await Hive.close();
    await sl.reset();
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    folder = Directory.systemTemp.createTempSync('cold_start');
    Hive.init(folder.path);
  });

  tearDown(() async {
    await stop();
    folder.deleteSync(recursive: true);
  });

  test('entries are still there, and up to date, after a restart', () async {
    final now = DateTime.now();
    ExpenseModel expense(String id, {DateTime? deletedAt}) => ExpenseModel(
      id: id,
      title: id,
      amount: 5,
      date: now,
      accountId: 'cash',
      deletedAt: deletedAt,
    );

    await start();
    await sl<Box<ExpenseModel>>().putAll({
      'kept': expense('kept'),
      'just deleted': expense('just deleted', deletedAt: now),
      'deleted long ago': expense(
        'deleted long ago',
        deletedAt: now.subtract(const Duration(days: 400)),
      ),
    });
    await stop();

    await start();
    expect(sl<Box<ExpenseModel>>().keys, {'kept', 'just deleted'});
    expect(sl<Box<ExpenseModel>>().get('kept')?.amount, 5);
  });

  test('the browser tests start from the demo data alone', () async {
    await start();
    final prefs = sl<SharedPreferences>();
    await prefs.setBool(PrefKeys.setupSkipped, true);
    await E2EBootstrap.reset();

    expect(prefs.getBool(PrefKeys.setupSkipped), isNull);
    expect(sl<Box<ExpenseModel>>().length, DemoData.sampleExpenses.length);
    expect(sl<Box<GoalModel>>().length, DemoData.sampleGoals.length);
    expect(
      sl<Box<RecurringRuleModel>>().length,
      DemoData.sampleRecurringRules.length,
    );
  });
}
