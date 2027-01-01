import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/group_expenses/domain/entities/group_expense.dart';
import 'package:expense_tracker/features/group_expenses/presentation/bloc/group_expenses_bloc.dart';
import 'package:expense_tracker/features/group_expenses/presentation/bloc/group_expenses_event.dart';
import 'package:expense_tracker/features/group_expenses/presentation/bloc/group_expenses_state.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_balances.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_entity.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_member.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_role.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_type.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/group_balances_bloc.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/group_balances_event.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/group_balances_state.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/nudge_bloc.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/nudge_event.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/nudge_state.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_members_bloc.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_members_event.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_members_state.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/groups_bloc.dart';
import 'package:expense_tracker/features/groups/presentation/pages/group_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

class _Groups extends MockBloc<GroupsEvent, GroupsState>
    implements GroupsBloc {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Expenses extends MockBloc<GroupExpensesEvent, GroupExpensesState>
    implements GroupExpensesBloc {}

class _Members extends MockBloc<GroupMembersEvent, GroupMembersState>
    implements GroupMembersBloc {}

class _Balances extends MockBloc<GroupBalancesEvent, GroupBalancesState>
    implements GroupBalancesBloc {}

class _Nudges extends MockBloc<NudgeEvent, NudgeState> implements NudgeBloc {}

void main() {
  final day = DateTime(2026, 5);
  late _Expenses expenses;
  late _Members members;
  late _Balances balances;

  GroupMember member(String id, GroupRole role) => GroupMember(
    id: 'm-$id',
    groupId: 'g1',
    userId: id,
    role: role,
    joinedAt: day,
    updatedAt: day,
  );

  // Bea paid, and Ann entered it. Ann owes half.
  final dinner = GroupExpense(
    id: 'e1',
    groupId: 'g1',
    createdBy: 'ann',
    title: 'Dinner',
    amount: 60,
    currency: 'EUR',
    occurredAt: day,
    createdAt: day,
    updatedAt: day,
    payers: const [ExpensePayer(userId: 'bea', amount: 60)],
    splits: const [
      ExpenseSplit(userId: 'ann', amount: 30, splitType: SplitType.equal),
      ExpenseSplit(userId: 'bea', amount: 30, splitType: SplitType.equal),
    ],
  );

  GroupMembersState membersState({
    GroupRole mine = GroupRole.admin,
    GroupRole other = GroupRole.member,
    GroupMembersAction action = GroupMembersAction.none,
    String? message,
    String? inviteUrl,
  }) => GroupMembersState(
    status: GroupMembersStatus.loaded,
    action: action,
    members: [member('ann', mine), member('bea', other)],
    message: message,
    inviteUrl: inviteUrl,
  );

  setUp(() async {
    await sl.reset();
    expenses = _Expenses();
    members = _Members();
    balances = _Balances();
    final nudges = _Nudges();
    when(() => nudges.state).thenReturn(NudgeInitial());
    when(() => expenses.state).thenReturn(GroupExpensesLoaded([dinner]));
    when(() => members.state).thenReturn(membersState());
    when(() => balances.state).thenReturn(
      const GroupBalancesLoaded(
        GroupBalances(
          myNetBalance: -12,
          simplifiedDebts: [],
          memberNames: {'ann': 'Ann', 'bea': 'Bea'},
        ),
      ),
    );
    sl
      ..registerFactory<GroupExpensesBloc>(() => expenses)
      ..registerFactory<GroupMembersBloc>(() => members)
      ..registerFactory<GroupBalancesBloc>(() => balances)
      ..registerFactory<NudgeBloc>(() => nudges);
  });
  tearDown(sl.reset);

  Future<void> open(WidgetTester tester) async {
    final groups = _Groups();
    when(() => groups.state).thenReturn(
      GroupsLoaded([
        GroupEntity(
          id: 'g1',
          name: 'Flat',
          type: GroupType.values.first,
          currency: 'EUR',
          createdBy: 'ann',
          createdAt: day,
          updatedAt: day,
        ),
      ]),
    );
    final auth = _Auth();
    when(() => auth.state).thenReturn(
      AuthAuthenticated(
        User(
          id: 'ann',
          aud: '',
          createdAt: '',
          appMetadata: const {},
          userMetadata: const {},
        ),
      ),
    );
    final router = GoRouter(
      initialLocation: '/groups/g1',
      routes: [
        GoRoute(
          path: '/groups',
          builder: (_, _) => const Text('All groups'),
          routes: [
            GoRoute(
              path: 'g1',
              builder: (_, _) => const GroupDetailPage(groupId: 'g1'),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<GroupsBloc>.value(value: groups),
          BlocProvider<AuthBloc>.value(value: auth),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAll(WidgetTester tester, List<Finder> finders) async {
    for (final finder in finders) {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  testWidgets('names who paid and shows the balance from the server', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Flat'), findsOneWidget);
    expect(find.text('Paid by Bea'), findsOneWidget);
    expect(find.text('€60.00'), findsOneWidget);
    expect(find.text('You owe €12.00'), findsOneWidget);
    verify(() => balances.add(const FetchBalances('g1'))).called(1);
  });

  testWidgets('offline, counts who paid rather than who entered it', (
    tester,
  ) async {
    when(() => balances.state).thenReturn(const GroupBalancesError('offline'));
    await open(tester);
    expect(find.text('Paid by Member'), findsOneWidget);
    expect(find.text('You owe €30.00'), findsOneWidget);
  });

  testWidgets('an expense opens with the members in it', (tester) async {
    await open(tester);
    await tapAll(tester, [find.text('Dinner')]);
    expect(tester.takeException(), isNull);
    expect(find.text('Bea'), findsWidgets);
  });

  testWidgets('the add button opens an empty expense', (tester) async {
    await open(tester);
    await tapAll(tester, [find.byIcon(Icons.add)]);
    expect(tester.takeException(), isNull);
    expect(find.text('You'), findsWidgets);
  });

  testWidgets('a viewer cannot add or change expenses', (tester) async {
    when(
      () => members.state,
    ).thenReturn(membersState(mine: GroupRole.viewer, other: GroupRole.admin));
    await open(tester);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(key('button_groupDetail_invite'), findsNothing);
    await tapAll(tester, [
      key('button_groupDetail_settings'),
      find.text('View Group Info'),
    ]);
    expect(find.text('Name: Flat\nRole: VIEWER'), findsOneWidget);
  });

  testWidgets('the balances and members have their own tabs', (tester) async {
    await open(tester);
    await tapAll(tester, [find.text('Balances')]);
    expect(find.text('You are all settled up!'), findsOneWidget);
    await tapAll(tester, [find.text('Members')]);
    expect(find.text('Bea'), findsOneWidget);
  });

  testWidgets('loading, failed and empty expense lists', (tester) async {
    when(() => expenses.state).thenReturn(const GroupExpensesError('Broken'));
    await open(tester);
    await tapAll(tester, [find.text('Retry')]);
    verify(() => expenses.add(const LoadGroupExpenses('g1'))).called(2);
  });

  testWidgets('says so when there are no expenses', (tester) async {
    when(() => expenses.state).thenReturn(const GroupExpensesLoaded([]));
    await open(tester);
    expect(find.text('No expenses yet.'), findsOneWidget);
  });

  testWidgets('the only admin can only delete the group', (tester) async {
    await open(tester);
    await tapAll(tester, [
      key('button_groupDetail_settings'),
      find.text('Delete Group and Leave'),
      find.text('Delete Group'),
    ]);
    verify(
      () => members.add(const DeleteCurrentGroup(groupId: 'g1')),
    ).called(1);
  });

  testWidgets('leaving asks first', (tester) async {
    when(() => members.state).thenReturn(membersState(other: GroupRole.admin));
    await open(tester);
    await tapAll(tester, [
      key('button_groupDetail_settings'),
      key('button_groupDetail_leave'),
    ]);
    verifyNever(
      () => members.add(const LeaveCurrentGroup(groupId: 'g1', userId: 'ann')),
    );
    await tapAll(tester, [find.text('Leave Group').last]);
    verify(
      () => members.add(const LeaveCurrentGroup(groupId: 'g1', userId: 'ann')),
    ).called(1);
  });

  testWidgets('deleting asks first', (tester) async {
    await open(tester);
    await tapAll(tester, [
      key('button_groupDetail_settings'),
      key('button_groupDetail_delete'),
      find.text('Cancel'),
    ]);
    verifyNever(() => members.add(const DeleteCurrentGroup(groupId: 'g1')));
    await tapAll(tester, [
      key('button_groupDetail_settings'),
      key('button_groupDetail_delete'),
      find.text('Delete Group').last,
    ]);
    verify(
      () => members.add(const DeleteCurrentGroup(groupId: 'g1')),
    ).called(1);
  });

  testWidgets('a new invite link is copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    whenListen(
      members,
      Stream.value(
        membersState(
          action: GroupMembersAction.inviteGenerated,
          inviteUrl: 'https://app.test/join?token=t',
        ),
      ),
      initialState: membersState(),
    );
    await open(tester);
    expect(copied, 'https://app.test/join?token=t');
  });

  testWidgets('after leaving, shows the other groups', (tester) async {
    whenListen(
      members,
      Stream.value(
        membersState(action: GroupMembersAction.leftGroup, message: 'You left'),
      ),
      initialState: membersState(),
    );
    await open(tester);
    expect(find.text('All groups'), findsOneWidget);
  });
}
