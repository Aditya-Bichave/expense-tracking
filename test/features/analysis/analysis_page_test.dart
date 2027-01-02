import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_cubit.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_page.dart';
import 'package:expense_tracker/features/analysis/presentation/charts.dart';
import 'package:expense_tracker/features/analysis/presentation/deep_sections.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/features/transactions/domain/usecases/get_transactions_usecase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'analysis_test.dart' show earn, spend;

class _Analysis extends MockCubit<AnalysisState> implements AnalysisCubit {}

class _Settings extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class _Plan extends MockCubit<SubscriptionState> implements SubscriptionCubit {}

class _GetTransactions extends Mock implements GetTransactionsUseCase {}

class _Accounts extends Mock implements AssetAccountRepository {}

void main() {
  final now = DateTime(2026, 6, 15, 18);
  final year = AnalysisData(
    now: now,
    balance: 4000,
    transactions: [
      for (var back = 0; back < 13; back++) ...[
        earn(DateTime(2026, 6 - back), 3000),
        spend(DateTime(2026, 6 - back, 2), 1000, title: 'Rent', of: 'Home'),
        spend(
          DateTime(2026, 6 - back, 4),
          back < 3 ? 15 : 12,
          title: 'Streamflix',
          of: 'Fun',
        ),
        for (var day = 1; day < 15; day += 2)
          spend(
            DateTime(2026, 6 - back, day, 12),
            20.0 + day - back,
            title: 'Market ${'abcdefg'[day ~/ 2]}',
          ),
      ],
      spend(DateTime(2026, 6, 9), 400, title: 'Birthday dinner'),
      spend(DateTime(2026, 6, 10), 90, title: 'Train', of: 'Travel'),
    ],
  );

  Future<void> pump(
    WidgetTester tester, {
    AnalysisState? state,
    bool isPro = true,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool reduceMotion = false,
  }) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final analysis = _Analysis();
    final settings = _Settings();
    final plan = _Plan();
    when(() => analysis.state).thenReturn(state ?? AnalysisState(data: year));
    when(analysis.load).thenAnswer((_) async {});
    when(() => settings.state).thenReturn(const SettingsState());
    when(() => plan.state).thenReturn(SubscriptionState(isPro: isPro));
    final themes = AppTheme.buildTheme(UIMode.glass, AppTheme.glassPulse);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AnalysisCubit>.value(value: analysis),
          BlocProvider<SettingsBloc>.value(value: settings),
          BlocProvider<SubscriptionCubit>.value(value: plan),
        ],
        child: MaterialApp(
          theme: brightness == Brightness.light ? themes.light : themes.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: const AnalysisPage(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
  }

  /// Scrolls through the whole page and returns every text on the way.
  Future<Set<String>> readAll(WidgetTester tester) async {
    final texts = <String>{};
    for (var i = 0; i < 60; i++) {
      texts.addAll(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? t.textSpan?.toPlainText() ?? ''),
      );
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      if (position.pixels >= position.maxScrollExtent) break;
      position.jumpTo(
        (position.pixels + 500).clamp(0, position.maxScrollExtent),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
    }
    return texts;
  }

  testWidgets('basic shows eight analyses to everyone', (tester) async {
    await pump(tester, isPro: false);
    final texts = await readAll(tester);
    expect(
      texts,
      containsAll([
        'Where it went',
        'Day by day',
        'Compared with the month before',
        'Income and spending',
        'What you kept',
        'Days of the week, over twelve weeks',
        'Biggest purchases',
        'Where you paid',
        'Reports with filters',
      ]),
    );
  });

  testWidgets('deep is for Pro', (tester) async {
    await pump(tester, isPro: false);
    await tester.tap(find.text('Deep'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('See Pro'), findsOneWidget);
    expect(find.byType(FlowChart), findsNothing);
  });

  for (final (name, scale, brightness) in [
    ('at the normal size', 1.0, Brightness.light),
    ('with large text in the dark', 2.0, Brightness.dark),
  ]) {
    testWidgets('deep shows twelve analyses $name', (tester) async {
      await pump(tester, textScale: scale, brightness: brightness);
      await readAll(tester);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Deep'));
      await tester.pump(const Duration(seconds: 2));
      final texts = await readAll(tester);
      expect(
        texts,
        containsAll([for (final (_, title) in deepAnalyses) title]),
      );
      expect(texts.where((t) => t.startsWith('Needs')), isEmpty);
      expect(texts, contains('Birthday dinner · Jun 9'));
      expect(texts.any((t) => t.contains('NaN') || t.contains('∞')), isFalse);
    });
  }

  testWidgets('little history says what it waits for', (tester) async {
    await pump(
      tester,
      state: AnalysisState(
        data: AnalysisData(now: now, transactions: [spend(now, 5)]),
      ),
      reduceMotion: true,
    );
    await readAll(tester);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deep'));
    await tester.pumpAndSettle();
    final texts = await readAll(tester);
    expect(texts.where((t) => t.startsWith('Needs')).length, greaterThan(5));
  });

  testWidgets('a chart tells the value that is tapped', (tester) async {
    await pump(tester, isPro: false);
    await tester.scrollUntilVisible(
      find.byType(BarsChart).first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(seconds: 2));
    final chart = tester.getRect(find.byType(BarsChart).first);
    await tester.tapAt(chart.topLeft + const Offset(4, 20));
    await tester.pump();
    expect(find.textContaining('June 1:'), findsOneWidget);
    await tester.dragFrom(
      chart.topLeft + const Offset(4, 20),
      const Offset(400, 0),
    );
    await tester.pump();
    expect(find.textContaining('June 30:'), findsOneWidget);
  });

  testWidgets('the month can be changed, within the year', (tester) async {
    await pump(tester);
    expect(find.text('June 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Earlier month'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('May 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Later month'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('June 2026'), findsOneWidget);
  });

  testWidgets('a new month without entries starts with the last one', (
    tester,
  ) async {
    await pump(
      tester,
      state: AnalysisState(
        data: AnalysisData(
          now: DateTime(2026, 7, 2),
          transactions: [spend(DateTime(2026, 6, 9), 400)],
        ),
      ),
    );
    expect(find.text('June 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Later month'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('July 2026'), findsOneWidget);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    await pump(tester, state: const AnalysisState(failed: true));
    await tester.tap(find.byType(OutlinedButton));
    verify(
      tester.element(find.byType(AnalysisPage)).read<AnalysisCubit>().load,
    ).called(1);
  });

  testWidgets('no entries invite to add one', (tester) async {
    await pump(
      tester,
      state: AnalysisState(
        data: AnalysisData(now: now, transactions: const []),
      ),
    );
    expect(find.text('Add an expense'), findsOneWidget);
  });

  group('cubit', () {
    late _GetTransactions getTransactions;
    late _Accounts accounts;
    late StreamController<DataChangedEvent> changes;
    setUpAll(() => registerFallbackValue(const GetTransactionsParams()));
    setUp(() {
      getTransactions = _GetTransactions();
      accounts = _Accounts();
      changes = StreamController.broadcast();
      when(accounts.getAssetAccounts).thenAnswer((_) async => const Right([]));
      when(
        () => getTransactions(any()),
      ).thenAnswer((_) async => Right([spend(now, 5)]));
    });
    AnalysisCubit build() => AnalysisCubit(
      getTransactions: getTransactions,
      accounts: accounts,
      changes: changes.stream,
      now: () => now,
    );

    test('loads again after a change, and keeps the data on failure', () async {
      final cubit = build();
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.data!.expenses, hasLength(1));

      when(
        () => getTransactions(any()),
      ).thenAnswer((_) async => const Left(CacheFailure('broken')));
      changes.add(
        const DataChangedEvent(
          type: DataChangeType.expense,
          reason: DataChangeReason.added,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cubit.state.failed, isTrue);
      expect(cubit.state.data, isNotNull);
    });
  });
}
