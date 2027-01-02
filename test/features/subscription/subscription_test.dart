import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/subscription/data/supabase_subscription_repository.dart';
import 'package:expense_tracker/features/subscription/domain/subscription.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/features/subscription/presentation/upgrade_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/pump_app.dart';

class _Repository extends Mock implements SubscriptionRepository {}

class _Cubit extends MockCubit<SubscriptionState>
    implements SubscriptionCubit {}

class _Client extends Mock implements SupabaseClient {}

class _Auth extends Mock implements GoTrueClient {}

class _Functions extends Mock implements FunctionsClient {}

void main() {
  final now = DateTime.utc(2026, 6, 20);
  Subscription plan(String status, {int days = 10, bool ending = false}) =>
      Subscription(
        status: status,
        provider: 'stripe',
        currentPeriodEnd: now.add(Duration(days: days)),
        cancelAtPeriodEnd: ending,
      );
  const yearly = BillingPrice(
    id: 'price_y',
    isYearly: true,
    unitAmount: 3600,
    currency: 'USD',
    trialDays: 7,
  );

  group('Subscription', () {
    test('gives Pro while it runs, with a few days of grace', () {
      for (final status in ['active', 'trialing', 'past_due']) {
        expect(plan(status).isProAt(now), isTrue, reason: status);
      }
      expect(plan('active', days: -2).isProAt(now), isTrue);
      expect(plan('active', days: -4).isProAt(now), isFalse);
      for (final status in ['canceled', 'unpaid', 'incomplete', 'paused']) {
        expect(plan(status).isProAt(now), isFalse, reason: status);
      }
      expect(
        const Subscription(status: 'active', provider: 's').isProAt(now),
        isFalse,
      );
    });

    test('survives the trip through the cache', () {
      final original = plan('active', ending: true);
      expect(Subscription.fromJson(original.toJson()), original);
    });

    test('prices know currencies without cents', () {
      expect(yearly.amount, 36);
      expect(yearly.perMonth, 3);
      final yen = BillingPrice.fromJson(const {
        'id': 'p',
        'billing_interval': 'month',
        'unit_amount': 500,
        'currency': 'jpy',
      });
      expect((yen.amount, yen.currency, yen.trialDays), (500, 'JPY', 0));
    });
  });

  group('SubscriptionCubit', () {
    late _Repository repository;
    late SubscriptionCubit cubit;

    setUp(() {
      repository = _Repository();
      when(() => repository.userId).thenReturn('u');
      when(() => repository.cached()).thenReturn(null);
      cubit = SubscriptionCubit(repository, now: () => now);
    });
    tearDown(() => cubit.close());

    test('stays Pro offline on what was last known', () async {
      when(() => repository.cached()).thenReturn(plan('active'));
      when(() => repository.fetch()).thenThrow(Exception('offline'));
      await cubit.refresh();
      expect(cubit.state.isPro, isTrue);
    });

    test('the server has the last word', () async {
      when(() => repository.cached()).thenReturn(plan('active'));
      when(() => repository.fetch()).thenAnswer((_) async => null);
      await cubit.refresh();
      expect(cubit.state.isPro, isFalse);
    });

    test('waits for a payment that is confirmed late', () async {
      var calls = 0;
      when(
        () => repository.fetch(),
      ).thenAnswer((_) async => ++calls < 3 ? null : plan('active'));
      await cubit.waitForPro(interval: Duration.zero);
      expect(cubit.state.isPro, isTrue);
      expect(calls, 3);
    });

    test('passes on what billing says, and only that', () async {
      when(
        () => repository.startCheckout(any()),
      ).thenThrow(const BillingException('You already have Pro.'));
      expect(await cubit.checkout('p'), isNull);
      expect(cubit.state.error, 'You already have Pro.');
      expect(cubit.state.isOpening, isFalse);

      when(() => repository.openPortal()).thenThrow(Exception('secret stack'));
      expect(await cubit.portal(), isNull);
      expect(cubit.state.error, isNot(contains('secret')));
    });

    test('reports prices that did not load', () async {
      when(() => repository.prices()).thenThrow(Exception());
      await cubit.loadPrices();
      expect(cubit.state.pricesFailed, isTrue);
    });
  });

  group('SupabaseSubscriptionRepository', () {
    late _Functions functions;
    late _Auth auth;
    late SupabaseSubscriptionRepository repository;
    late SharedPreferences prefs;

    User user(String id) => User(
      id: id,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-01-01',
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'subscription_v1_a':
            '{"status":"active","provider":"stripe",'
            '"current_period_end":"2026-07-01T00:00:00Z"}',
        'subscription_v1_broken': 'not json',
      });
      prefs = await SharedPreferences.getInstance();
      final client = _Client();
      functions = _Functions();
      auth = _Auth();
      when(() => client.auth).thenReturn(auth);
      when(() => client.functions).thenReturn(functions);
      repository = SupabaseSubscriptionRepository(client, prefs);
    });

    test('keeps the cache apart per user and ignores a broken one', () {
      when(() => auth.currentUser).thenReturn(user('a'));
      expect(repository.cached()?.status, 'active');
      when(() => auth.currentUser).thenReturn(user('b'));
      expect(repository.cached(), isNull);
      when(() => auth.currentUser).thenReturn(user('broken'));
      expect(repository.cached(), isNull);
      when(() => auth.currentUser).thenReturn(null);
      expect(repository.cached(), isNull);
    });

    test('opens only https pages and shows only messages meant for people', () {
      void answer(Object data) => when(
        () => functions.invoke('billing', body: any(named: 'body')),
      ).thenAnswer((_) async => FunctionResponse(data: data, status: 200));
      void fail(int status) =>
          when(
            () => functions.invoke('billing', body: any(named: 'body')),
          ).thenThrow(
            FunctionException(status: status, details: {'error': 'Reason'}),
          );

      answer({'url': 'https://checkout.example.test/x'});
      expect(
        repository.startCheckout('p'),
        completion(Uri.parse('https://checkout.example.test/x')),
      );
      answer({'url': 'javascript:alert(1)'});
      expect(repository.openPortal(), throwsFormatException);
      fail(409);
      expect(
        repository.openPortal(),
        throwsA(
          isA<BillingException>().having((e) => e.message, 'text', 'Reason'),
        ),
      );
      fail(500);
      expect(
        repository.openPortal(),
        throwsA(
          isA<BillingException>().having(
            (e) => e.message,
            'text',
            isNot('Reason'),
          ),
        ),
      );
    });
  });

  group('UpgradePage', () {
    late _Cubit cubit;

    setUp(() {
      cubit = _Cubit();
      when(() => cubit.loadPrices()).thenAnswer((_) async {});
      when(() => cubit.refresh()).thenAnswer((_) async {});
      when(() => cubit.waitForPro()).thenAnswer((_) async {});
      when(() => cubit.checkout(any())).thenAnswer((_) async => null);
    });

    Future<void> pump(
      WidgetTester tester,
      SubscriptionState state, {
      bool canBuy = true,
      bool returned = false,
    }) async {
      tester.view.physicalSize = const Size(1200, 3600);
      addTearDown(tester.view.reset);
      when(() => cubit.state).thenReturn(state);
      await pumpWidgetWithProviders(
        tester: tester,
        blocProviders: [BlocProvider<SubscriptionCubit>.value(value: cubit)],
        widget: UpgradePage(canBuy: canBuy, returnedFromCheckout: returned),
      );
    }

    testWidgets('sells the chosen price', (tester) async {
      await pump(
        tester,
        const SubscriptionState(isSignedIn: true, prices: [yearly]),
      );
      await tester.tap(find.byKey(const ValueKey('upgrade_buy')));
      verify(() => cubit.checkout('price_y')).called(1);
    });

    testWidgets('sells nothing inside a phone app', (tester) async {
      await pump(
        tester,
        const SubscriptionState(isSignedIn: true, prices: [yearly]),
        canBuy: false,
      );
      expect(find.byKey(const ValueKey('upgrade_buy')), findsNothing);
    });

    testWidgets('looks for the payment after checkout', (tester) async {
      await pump(
        tester,
        SubscriptionState(
          isPro: true,
          isSignedIn: true,
          subscription: plan('active', ending: true),
        ),
        returned: true,
      );
      verify(() => cubit.waitForPro()).called(1);
      expect(find.textContaining('Ends '), findsOneWidget);
    });
  });
}
