import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/main_shell.dart';
import 'package:expense_tracker/ui_kit/glass/glass_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers/mocks.dart';

// Use StatefulWidget to satisfy inheritance
class FakeStatefulNavigationShell extends StatefulWidget
    implements StatefulNavigationShell {
  @override
  final int currentIndex;

  final void Function(int index)? onGo;

  const FakeStatefulNavigationShell({
    this.currentIndex = 0,
    this.onGo,
    super.key,
  });

  @override
  State<FakeStatefulNavigationShell> createState() =>
      _FakeStatefulNavigationShellState();

  @override
  void goBranch(int index, {bool initialLocation = false}) => onGo?.call(index);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStatefulNavigationShellState
    extends State<FakeStatefulNavigationShell> {
  @override
  Widget build(BuildContext context) => Container();
}

void main() {
  late FakeStatefulNavigationShell fakeShell;
  late MockSettingsBloc mockSettingsBloc;

  setUp(() {
    fakeShell = const FakeStatefulNavigationShell(currentIndex: 0);
    mockSettingsBloc = MockSettingsBloc();

    when(() => mockSettingsBloc.state).thenReturn(const SettingsState());
    when(
      () => mockSettingsBloc.stream,
    ).thenAnswer((_) => Stream<SettingsState>.empty().asBroadcastStream());
  });

  testWidgets('MainShell renders navigation bar and body', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<SettingsBloc>.value(
          value: mockSettingsBloc,
          child: MainShell(navigationShell: fakeShell),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BottomNavigationBar), findsOneWidget);
    final bottomNav = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    expect(bottomNav.currentIndex, 0);

    // Dashboard (index 0) has FAB
    expect(find.byType(FloatingActionButton), findsOneWidget);
    final fab = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(fab.tooltip, 'Add Transaction');
    expect(
      find.descendant(
        of: find.byType(FloatingActionButton),
        matching: find.byIcon(Icons.add),
      ),
      findsOneWidget,
    );
  });

  group('glass', () {
    final went = <int>[];

    Future<void> pump(WidgetTester tester, Size size, {int tab = 0}) async {
      went.clear();
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildTheme(
            UIMode.glass,
            AppTheme.glassElectric,
          ).light,
          home: BlocProvider<SettingsBloc>.value(
            value: mockSettingsBloc,
            child: MainShell(
              navigationShell: FakeStatefulNavigationShell(
                currentIndex: tab,
                onGo: went.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('phones get a short bar, with the rest under More', (
      tester,
    ) async {
      await pump(tester, const Size(360, 740));
      expect(find.byType(GlassNavBar), findsOneWidget);
      expect(find.byTooltip('Add Transaction'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Savings Lab'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(went, [6]);
    });

    testWidgets('a screen reader finds the page and what is above it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const Size(360, 740));
      final page = find.descendant(
        of: find.byType(Expanded),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.container &&
              w.child is FakeStatefulNavigationShell,
        ),
      );
      expect(page, findsOneWidget);
      semantics.dispose();
    });

    testWidgets('wide windows get a rail with every tab', (tester) async {
      await pump(tester, const Size(1280, 800), tab: 4);
      expect(find.byType(GlassNavBar), findsNothing);
      expect(find.byType(GlassNavRail), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the rail fits a low window', (tester) async {
      await pump(tester, const Size(1000, 420));
      expect(tester.takeException(), isNull);
    });
  });
}
