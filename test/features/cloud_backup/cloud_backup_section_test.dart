import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_lifecycle.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_section.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Backup extends MockCubit<CloudBackupState> implements CloudBackupCubit {}

void main() {
  final copy = CloudBackup(id: 'b1', createdAt: DateTime(2026, 5), records: 42);
  late _Backup cubit;
  setUpAll(() => registerFallbackValue(copy));
  setUp(() {
    cubit = _Backup();
    when(cubit.turnOn).thenAnswer((_) async {});
    when(cubit.keepThisDevice).thenAnswer((_) async {});
    when(cubit.flush).thenAnswer((_) async {});
    when(cubit.resume).thenAnswer((_) async {});
    when(
      () => cubit.turnOff(deleteCopies: any(named: 'deleteCopies')),
    ).thenAnswer((_) async {});
    when(() => cubit.restore(any())).thenAnswer((_) async => true);
  });

  Future<void> pump(WidgetTester tester, CloudBackupState state) async {
    when(() => cubit.state).thenReturn(state);
    final themes = AppTheme.buildTheme(UIMode.glass, AppTheme.glassPulse);
    await tester.pumpWidget(
      BlocProvider<CloudBackupCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: themes.light,
          home: const Scaffold(
            body: CloudBackupLifecycle(
              child: SingleChildScrollView(child: CloudBackupSection()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final toggle = find.byKey(const ValueKey('cloud_backup_switch'));

  testWidgets('a guest is asked to sign in', (tester) async {
    await pump(tester, const CloudBackupState());
    expect(find.text('Sign in to keep a copy of your data'), findsOneWidget);
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
  });

  testWidgets('it is turned on with the switch', (tester) async {
    await pump(tester, const CloudBackupState(isSignedIn: true));
    await tap(tester, toggle);
    verify(cubit.turnOn).called(1);
  });

  testWidgets('turning it off asks what to do with the copies', (tester) async {
    await pump(
      tester,
      CloudBackupState(isSignedIn: true, isOn: true, backups: [copy]),
    );
    expect(find.textContaining('Last copy:'), findsOneWidget);
    await tap(tester, toggle);
    await tap(tester, find.text('Turn off and delete copies'));
    verify(() => cubit.turnOff(deleteCopies: true)).called(1);
    await tap(tester, toggle);
    await tap(tester, find.text('Turn off'));
    verify(() => cubit.turnOff(deleteCopies: false)).called(1);
  });

  testWidgets('a copy is restored only after confirming', (tester) async {
    await pump(tester, CloudBackupState(isSignedIn: true, backups: [copy]));
    await tap(tester, find.text('Restore a backup'));
    await tap(tester, find.text('42 entries'));
    await tap(tester, find.text('Cancel'));
    verifyNever(() => cubit.restore(any()));

    await tap(tester, find.text('Restore a backup'));
    await tap(tester, find.text('42 entries'));
    await tap(tester, find.text('Restore'));
    verify(() => cubit.restore(copy)).called(1);
    expect(find.text('Your data is back'), findsOneWidget);
  });

  testWidgets('two different states let the user choose', (tester) async {
    await pump(
      tester,
      CloudBackupState(
        isSignedIn: true,
        isOn: true,
        status: CloudBackupStatus.choose,
        backups: [copy],
      ),
    );
    await tap(tester, find.text('Keep what is here'));
    verify(cubit.keepThisDevice).called(1);
  });

  testWidgets('failure and work in progress are shown', (tester) async {
    for (final (status, text) in [
      (CloudBackupStatus.failed, 'Could not reach the server'),
      (CloudBackupStatus.working, 'Working on it'),
    ]) {
      await pump(
        tester,
        CloudBackupState(isSignedIn: true, isOn: true, status: status),
      );
      expect(find.textContaining(text), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('leaving the app saves, returning tries again', (tester) async {
    await pump(tester, const CloudBackupState());
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    verify(cubit.flush).called(1);
    verify(cubit.resume).called(1);
  });
}
