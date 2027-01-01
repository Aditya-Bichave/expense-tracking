import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/auth/presentation/pages/new_password_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

void main() {
  testWidgets('saves a long enough password and returns to the app', (
    tester,
  ) async {
    final bloc = _MockAuthBloc();
    final states = StreamController<AuthState>.broadcast();
    addTearDown(states.close);
    whenListen(bloc, states.stream, initialState: AuthInitial());
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(
          path: '/new',
          builder: (_, _) => BlocProvider<AuthBloc>.value(
            value: bloc,
            child: const NewPasswordPage(),
          ),
        ),
        GoRoute(path: '/dashboard', builder: (_, _) => const Text('Home')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.enterText(find.byType(TextField), 'short');
    await tester.tap(find.text('Save'));
    await tester.pump();
    verifyNever(() => bloc.add(const AuthPasswordChanged('short')));

    await tester.enterText(find.byType(TextField), 'long enough');
    await tester.tap(find.text('Save'));
    verify(() => bloc.add(const AuthPasswordChanged('long enough'))).called(1);

    states.add(const AuthError('Not that one'));
    await tester.pumpAndSettle();
    expect(find.text('Not that one'), findsOneWidget);

    states.add(AuthPasswordUpdated());
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });
}
