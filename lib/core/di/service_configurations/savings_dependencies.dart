import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_cubit.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/cloud_backup/data/supabase_cloud_backup_repository.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/features/subscription/data/supabase_subscription_repository.dart';
import 'package:expense_tracker/features/subscription/domain/subscription.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';

class SavingsDependencies {
  static void register() {
    sl.registerFactory(
      () => AnalysisCubit(
        getTransactions: sl(),
        accounts: sl(),
        changes: sl<Stream<DataChangedEvent>>(),
      ),
    );
    sl.registerLazySingleton<CloudBackupRepository>(
      () => SupabaseCloudBackupRepository(sl()),
    );
    sl.registerFactory(
      () => CloudBackupCubit(
        repository: sl(),
        data: sl(),
        prefs: sl(),
        changes: sl<Stream<DataChangedEvent>>(),
        authChanges: sl<AuthRepository>().authStateChanges,
        onRestored: publishAllDataReplaced,
      ),
    );
    sl.registerFactory(
      () => SavingsCubit(
        getTransactions: sl(),
        recurring: sl(),
        goals: sl(),
        accounts: sl(),
        dataChanges: sl<Stream<DataChangedEvent>>(),
        prefs: sl(),
      ),
    );
    sl.registerLazySingleton<SubscriptionRepository>(
      () => SupabaseSubscriptionRepository(sl(), sl()),
    );
    sl.registerFactory(
      () => SubscriptionCubit(
        sl(),
        authChanges: sl<AuthRepository>().authStateChanges,
      ),
    );
  }
}
