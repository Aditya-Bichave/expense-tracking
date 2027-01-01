import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/services/demo_mode_service.dart'; // Import Demo Service
import 'package:expense_tracker/features/settings/data/datasources/settings_local_data_source.dart';
import 'package:expense_tracker/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:expense_tracker/features/settings/domain/repositories/settings_repository.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/trash_bin/trash_bin_bloc.dart';
import 'package:local_auth/local_auth.dart';

class SettingsDependencies {
  static void register() {
    // Data Source
    sl.registerLazySingleton<SettingsLocalDataSource>(
      () => SettingsLocalDataSourceImpl(prefs: sl()),
    );
    // Repository
    sl.registerLazySingleton<SettingsRepository>(
      () => SettingsRepositoryImpl(localDataSource: sl()),
    );
    // Use Case and external deps
    sl.registerLazySingleton<LocalAuthentication>(() => LocalAuthentication());
    // BLoC
    // Provide a single instance so router and app share the same stream
    sl.registerLazySingleton<SettingsBloc>(
      () => SettingsBloc(
        settingsRepository: sl<SettingsRepository>(),
        demoModeService: sl<DemoModeService>(), // Provide the dependency
        prefs: sl<SharedPreferences>(),
      ),
    );

    sl.registerFactory<TrashBinBloc>(
      () => TrashBinBloc(expenseRepository: sl(), incomeRepository: sl()),
    );
  }
}
