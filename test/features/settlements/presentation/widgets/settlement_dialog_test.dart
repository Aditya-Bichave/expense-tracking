import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/groups/domain/entities/simplified_debt.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_bloc.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_event.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_state.dart';
import 'package:expense_tracker/features/settlements/presentation/widgets/settlement_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  String? launched;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched = url;
    return true;
  }
}

class _MockBloc extends MockBloc<SubmitSettlement, RecordSettlementState>
    implements RecordSettlementBloc {}

void main() {
  const submit = SubmitSettlement(
    groupId: 'g1',
    receiverId: 'u2',
    currency: 'INR',
  );
  late _MockBloc bloc;
  late _Launcher launcher;

  setUp(() {
    bloc = _MockBloc();
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    whenListen(
      bloc,
      const Stream<RecordSettlementState>.empty(),
      initialState: const RecordSettlementState(),
    );
  });

  /// Opens the dialog and returns what it closes with.
  Future<List<bool?>> open(
    WidgetTester tester, {
    String currency = 'INR',
  }) async {
    final results = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showDialog<bool>(
                context: context,
                builder: (_) => BlocProvider<RecordSettlementBloc>.value(
                  value: bloc,
                  child: SettlementDialog(
                    groupId: 'g1',
                    currency: currency,
                    debt: const SimplifiedDebt(
                      fromUserId: 'u1',
                      toUserId: 'u2',
                      amount: 500,
                      fromUserName: 'Me',
                      toUserName: 'Alice',
                      toUserUpi: 'alice@upi',
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('closes only once the payment is saved', (tester) async {
    whenListen(
      bloc,
      Stream.value(const RecordSettlementState(FormStatus.success)),
      initialState: const RecordSettlementState(),
    );
    expect(await open(tester), [true]);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('marking as paid records it and stays open', (tester) async {
    final results = await open(tester);
    expect(find.text('₹500.00'), findsOneWidget);
    await tester.tap(find.text('Mark as paid'));
    verify(() => bloc.add(submit)).called(1);
    expect(results, isEmpty);
  });

  testWidgets('shows why a payment was not saved', (tester) async {
    whenListen(
      bloc,
      const Stream<RecordSettlementState>.empty(),
      initialState: const RecordSettlementState(
        FormStatus.failure,
        'Not saved',
      ),
    );
    await open(tester);
    expect(find.text('Not saved'), findsOneWidget);
  });

  testWidgets('asks before recording a UPI payment', (tester) async {
    await open(tester);
    await tester.tap(find.text('Pay with UPI'));
    await tester.pumpAndSettle();
    expect(launcher.launched, contains('pa=alice@upi'));

    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    verifyNever(() => bloc.add(submit));

    await tester.tap(find.text('Pay with UPI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, record it'));
    await tester.pumpAndSettle();
    verify(() => bloc.add(submit)).called(1);
  });

  testWidgets('does not offer UPI for another currency', (tester) async {
    await open(tester, currency: 'USD');
    expect(find.text('Pay with UPI'), findsNothing);
    expect(find.text('\$500.00'), findsOneWidget);
  });
}
