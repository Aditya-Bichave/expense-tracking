import 'dart:convert';

import 'package:expense_tracker/core/auth/auth_session_service.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_bloc.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_event.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSession extends Mock implements AuthSessionService {}

class _MockUser extends Mock implements User {}

void main() {
  const submit = SubmitSettlement(
    groupId: 'g1',
    receiverId: 'u2',
    currency: 'INR',
  );
  late _MockSession session;
  late List<Map<String, dynamic>> saved;

  setUp(() {
    saved = [];
    session = _MockSession();
    final user = _MockUser();
    when(() => user.id).thenReturn('u1');
    when(() => session.currentUser).thenReturn(user);
  });

  RecordSettlementBloc build(
    Future<http.Response> Function(int attempt) answer,
  ) {
    final client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient((request) async {
        saved.add(jsonDecode(request.body) as Map<String, dynamic>);
        final response = await answer(saved.length);
        return http.Response(
          response.body,
          response.statusCode,
          headers: response.headers,
          request: request, // the client reads the method from it
        );
      }),
    );
    final bloc = RecordSettlementBloc(
      supabase: client,
      authSessionService: session,
      amount: 120.5,
    );
    addTearDown(bloc.close);
    return bloc;
  }

  Future<RecordSettlementState> finish(RecordSettlementBloc bloc) =>
      bloc.stream.firstWhere((s) => s.status != FormStatus.processing);

  test('saves the payment from the signed-in person', () async {
    final bloc = build((_) async => http.Response('', 201));
    bloc.add(submit);
    expect((await finish(bloc)).status, FormStatus.success);
    expect(saved.single, containsPair('from_user_id', 'u1'));
    expect(saved.single, containsPair('to_user_id', 'u2'));
    expect(saved.single, containsPair('amount', 120.5));
  });

  test('a retry after a lost answer records the payment once', () async {
    final bloc = build(
      (attempt) async => attempt == 1
          ? throw http.ClientException('connection lost')
          : http.Response(
              '{"code":"23505","message":"duplicate key"}',
              409,
              headers: {'content-type': 'application/json'},
            ),
    );
    bloc.add(submit);
    final failed = await finish(bloc);
    expect(failed.status, FormStatus.failure);
    expect(failed.errorMessage, isNot(contains('ClientException')));

    bloc.add(submit);
    expect((await finish(bloc)).status, FormStatus.success);
    expect(saved.first['id'], saved.last['id']);
  });

  test('fails without a session', () async {
    when(() => session.currentUser).thenReturn(null);
    final bloc = build((_) async => http.Response('', 201));
    bloc.add(submit);
    expect((await finish(bloc)).status, FormStatus.failure);
    expect(saved, isEmpty);
  });
}
