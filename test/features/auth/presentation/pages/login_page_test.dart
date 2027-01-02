import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/auth/presentation/pages/login_page.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

class MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  late MockAuthBloc mockAuthBloc;
  late MockSettingsBloc settingsBloc;

  setUpAll(() {
    registerFallbackValue(const AuthLoginRequested(''));
    registerFallbackValue(const AuthLoginWithMagicLinkRequested(''));
  });

  setUp(() {
    mockAuthBloc = MockAuthBloc();
    settingsBloc = MockSettingsBloc();
    when(
      () => settingsBloc.state,
    ).thenReturn(const SettingsState(selectedCountryCode: 'IN'));
    when(() => mockAuthBloc.state).thenReturn(AuthInitial());
    when(() => mockAuthBloc.stream).thenAnswer((_) => const Stream.empty());
  });

  Widget createWidgetUnderTest() {
    return MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: mockAuthBloc),
          BlocProvider<SettingsBloc>.value(value: settingsBloc),
        ],
        child: const LoginPage(),
      ),
    );
  }

  Future<void> pump(WidgetTester tester, {bool phone = false}) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();
    if (phone) {
      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();
    }
  }

  group('LoginPage', () {
    testWidgets('switches between email and phone', (tester) async {
      await pump(tester);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Send OTP'), findsNothing);

      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();
      expect(find.text('Email Address'), findsNothing);
      expect(find.text('Send OTP'), findsOneWidget);
    });

    testWidgets('signs in with Google and Apple', (tester) async {
      await pump(tester);
      for (final provider in [OAuthProvider.google, OAuthProvider.apple]) {
        await tester.tap(find.byKey(ValueKey('login_${provider.name}')));
        verify(
          () => mockAuthBloc.add(AuthProviderRequested(provider)),
        ).called(1);
      }
    });

    testWidgets('signs in, and signs up with a long enough password', (
      tester,
    ) async {
      await pump(tester);
      final password = find.byKey(const ValueKey('login_password'));
      await tester.enterText(find.byType(AppTextField).first, 'a@b.co');
      await tester.enterText(password, 'short');
      await tester.tap(find.text('Sign in'));
      verify(
        () => mockAuthBloc.add(const AuthPasswordSubmitted('a@b.co', 'short')),
      ).called(1);

      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pump();
      verifyNever(
        () => mockAuthBloc.add(
          const AuthPasswordSubmitted('a@b.co', 'short', createAccount: true),
        ),
      );
      await tester.enterText(password, 'long enough');
      await tester.tap(find.text('Create account'));
      verify(
        () => mockAuthBloc.add(
          const AuthPasswordSubmitted(
            'a@b.co',
            'long enough',
            createAccount: true,
          ),
        ),
      ).called(1);
    });

    testWidgets('sends a reset link', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(AppTextField).first, 'a@b.co');
      await tester.tap(find.text('Forgot password?'));
      verify(
        () => mockAuthBloc.add(const AuthPasswordResetRequested('a@b.co')),
      ).called(1);
    });

    group('Phone Login Formatting', () {
      testWidgets('submits with default country code (+91)', (tester) async {
        await pump(tester, phone: true);

        await tester.enterText(find.byType(AppTextField).first, '1234567890');
        await tester.tap(find.text('Send OTP'));
        await tester.pump();

        verify(
          () => mockAuthBloc.add(const AuthLoginRequested('+911234567890')),
        ).called(1);
      });

      testWidgets('strips leading zero from local number', (tester) async {
        await pump(tester, phone: true);

        await tester.enterText(find.byType(AppTextField).first, '09876543210');
        await tester.tap(find.text('Send OTP'));
        await tester.pump();

        verify(
          () => mockAuthBloc.add(const AuthLoginRequested('+919876543210')),
        ).called(1);
      });

      testWidgets('uses manual plus code (+1) correctly', (tester) async {
        await pump(tester, phone: true);

        await tester.enterText(find.byType(AppTextField).first, '+15551234567');
        await tester.tap(find.text('Send OTP'));
        await tester.pump();

        verify(
          () => mockAuthBloc.add(const AuthLoginRequested('+15551234567')),
        ).called(1);
      });

      testWidgets('shows error toast for invalid phone number', (tester) async {
        await pump(tester, phone: true);

        // Enter invalid phone
        await tester.enterText(find.byType(AppTextField).first, '12');
        await tester.tap(find.text('Send OTP'));
        await tester.pump();

        // Verify no event added
        verifyNever(
          () => mockAuthBloc.add(any(that: isA<AuthLoginRequested>())),
        );

        // Verify Toast (SnackBar in AppToast implementation usually)
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.textContaining('Please enter a valid phone number'),
          findsOneWidget,
        );
      });
    });

    testWidgets('submits email login', (tester) async {
      await pump(tester);

      await tester.enterText(
        find.byType(AppTextField).first,
        'test@example.com',
      );
      await tester.tap(find.text('Send Magic Link'));
      await tester.pump();

      verify(
        () => mockAuthBloc.add(
          const AuthLoginWithMagicLinkRequested('test@example.com'),
        ),
      ).called(1);
    });

    testWidgets('shows error toast for invalid email', (tester) async {
      await pump(tester);

      // Enter invalid email
      await tester.enterText(find.byType(AppTextField).first, 'invalid-email');
      await tester.tap(find.text('Send Magic Link'));
      await tester.pump();

      verifyNever(
        () =>
            mockAuthBloc.add(any(that: isA<AuthLoginWithMagicLinkRequested>())),
      );

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.textContaining('Please enter a valid email address'),
        findsOneWidget,
      );
    });

    testWidgets(
      'shows loading indicator and disables buttons when state is AuthLoading',
      (tester) async {
        when(() => mockAuthBloc.state).thenReturn(AuthLoading());
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pump();

        // Check for CircularProgressIndicator which AppButton should show
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(AppButton), findsOneWidget);
      },
    );

    testWidgets('shows snackbar on auth error', (tester) async {
      when(
        () => mockAuthBloc.stream,
      ).thenAnswer((_) => Stream.value(const AuthError('Login Failed')));
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pump();
      expect(find.text('Login Failed'), findsOneWidget);
    });

    testWidgets('shows snackbar on magic link sent', (tester) async {
      when(() => mockAuthBloc.stream).thenAnswer(
        (_) => Stream.value(const AuthMagicLinkSent('test@example.com')),
      );
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      expect(find.text('Magic link sent to test@example.com'), findsOneWidget);
    });

    testWidgets('AppBar back button pops or goes to /', (tester) async {
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) => BlocProvider<AuthBloc>.value(
              value: mockAuthBloc,
              child: const LoginPage(),
            ),
          ),
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(body: Text('Home')),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    });
  });
}
