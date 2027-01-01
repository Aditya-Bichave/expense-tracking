import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/services/downloader_service.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/profile/data/datasources/profile_local_data_source.dart';
import 'package:expense_tracker/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:expense_tracker/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:expense_tracker/features/profile/domain/entities/user_profile.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';
import 'package:expense_tracker/features/reports/domain/helpers/csv_export_helper.dart';
import 'package:expense_tracker/features/settings/data/datasources/settings_local_data_source.dart';
import 'package:expense_tracker/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// A Fake throws on everything that is asked of it, like broken storage.
class _BrokenSettings extends Fake implements SettingsLocalDataSource {}

class _BrokenProfiles extends Fake implements ProfileLocalDataSource {}

class _BrokenServer extends Fake implements ProfileRemoteDataSource {}

class _SignedOut extends Fake implements AuthRepository {}

class _Downloader extends Fake implements DownloaderService {}

class _Categories extends Fake implements SpendingCategoryReportData {}

class _Time extends Fake implements SpendingTimeReportData {}

class _IncomeExpense extends Fake implements IncomeExpenseReportData {}

class _Budgets extends Fake implements BudgetPerformanceReportData {}

class _Goals extends Fake implements GoalProgressReportData {}

/// Repositories turn whatever goes wrong below them into a [Failure].
void main() {
  Future<void> expectFailures(
    List<Future<Either<Object?, Object?>> Function()> operations,
  ) async {
    for (final (i, operation) in operations.indexed) {
      final result = await operation();
      expect(
        result.fold((l) => l, (r) => r),
        isA<Failure>(),
        reason: 'operation $i',
      );
    }
  }

  test('settings', () {
    final settings = SettingsRepositoryImpl(localDataSource: _BrokenSettings());
    return expectFailures([
      settings.getThemeMode,
      () => settings.saveThemeMode(ThemeMode.dark),
      settings.getPaletteIdentifier,
      () => settings.savePaletteIdentifier('x'),
      settings.getUIMode,
      () => settings.saveUIMode(UIMode.glass),
      settings.getSelectedCountryCode,
      () => settings.saveSelectedCountryCode('IN'),
    ]);
  });

  test('profile', () {
    final profiles = ProfileRepositoryImpl(
      _BrokenServer(),
      _BrokenProfiles(),
      _SignedOut(),
    );
    return expectFailures([
      profiles.getProfile,
      () => profiles.getProfile(forceRefresh: true),
      () => profiles.updateProfile(
        const UserProfile(
          id: 'x',
          fullName: 'x',
          currency: 'INR',
          timezone: 'UTC',
        ),
      ),
      () => profiles.uploadAvatar(File('x')),
      profiles.clearProfileCache,
    ]);
  });

  test('report export', () {
    final export = CsvExportHelper(downloaderService: _Downloader());
    return expectFailures([
      () => export.exportSpendingCategoryReport(_Categories(), 'x'),
      () => export.exportSpendingTimeReport(_Time(), 'x'),
      () => export.exportIncomeExpenseReport(_IncomeExpense(), 'x'),
      () => export.exportBudgetPerformanceReport(_Budgets(), 'x'),
      () => export.exportGoalProgressReport(_Goals(), 'x'),
    ]);
  });
}
