import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/report_filter/report_filter_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/report_filter_controls.dart';
import 'package:expense_tracker/l10n/app_localizations.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockReportFilterBloc
    extends MockBloc<ReportFilterEvent, ReportFilterState>
    implements ReportFilterBloc {}

void main() {
  late MockReportFilterBloc mockBloc;

  setUpAll(() {
    registerFallbackValue(ReportFilterState.initial());
    registerFallbackValue(const LoadFilterOptions());
  });

  setUp(() {
    mockBloc = MockReportFilterBloc();
    when(() => mockBloc.state).thenReturn(ReportFilterState.initial());
  });

  Widget createWidget() {
    return BlocProvider<ReportFilterBloc>.value(
      value: mockBloc,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ReportFilterControls()),
      ),
    );
  }

  testWidgets('renders ReportFilterControls', (tester) async {
    await tester.pumpWidget(createWidget());
    await tester.pumpAndSettle();
    expect(find.byType(ReportFilterControls), findsOneWidget);
  });

  testWidgets('showFilterSheet loads options and opens sheet when loaded', (
    tester,
  ) async {
    when(() => mockBloc.stream).thenAnswer(
      (_) => Stream.fromIterable([
        ReportFilterState.initial().copyWith(
          optionsStatus: FilterOptionsStatus.loaded,
        ),
      ]),
    );
    when(() => mockBloc.state).thenReturn(
      ReportFilterState.initial().copyWith(
        optionsStatus: FilterOptionsStatus.loaded,
      ),
    );

    await tester.pumpWidget(createWidget());
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(ReportFilterControls));
    ReportFilterControls.showFilterSheet(context);
    await tester.pumpAndSettle();

    expect(find.text('Filter Report Data'), findsOneWidget);
  });

  testWidgets('a chosen type is still chosen when applied', (tester) async {
    when(() => mockBloc.state).thenReturn(
      ReportFilterState.initial().copyWith(
        optionsStatus: FilterOptionsStatus.loaded,
      ),
    );
    await tester.pumpWidget(createWidget());
    ReportFilterControls.showFilterSheet(
      tester.element(find.byType(ReportFilterControls)),
    ).ignore();
    await tester.pumpAndSettle();

    await tester.tap(find.text('All Types'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income Only').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply Filters'));
    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();

    final event =
        verify(() => mockBloc.add(captureAny())).captured.single
            as UpdateReportFilters;
    expect(event.transactionType, TransactionType.income);
  });

  testWidgets('filters that cannot be loaded are not silent', (tester) async {
    when(() => mockBloc.state).thenReturn(
      ReportFilterState.initial().copyWith(
        optionsStatus: FilterOptionsStatus.error,
      ),
    );
    await tester.pumpWidget(createWidget());
    ReportFilterControls.showFilterSheet(
      tester.element(find.byType(ReportFilterControls)),
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
