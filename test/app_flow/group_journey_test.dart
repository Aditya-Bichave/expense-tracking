import 'dart:convert';

import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:expense_tracker/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import 'real_app.dart';

/// Expenses shared with others, without a connection.
void main() {
  setUp(() async {
    await startRealApp(
      signedInAs: 'a',
      server: (request) => request.url.path.endsWith('simplify-debts')
          ? http.Response(
              jsonEncode({
                'my_net_balance': -20,
                'simplified_debts': [
                  {
                    'from_user_id': 'a',
                    'to_user_id': 'b',
                    'amount': 20,
                    'from_user_name': 'Me',
                    'to_user_name': 'Asha',
                    'to_user_upi': 'asha@upi',
                  },
                ],
                'members': [
                  {'user_id': 'a', 'user_name': 'Me'},
                  {'user_id': 'b', 'user_name': 'Asha'},
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            )
          : null,
    );
    final day = DateTime(2026);
    for (final (group, people) in [
      ('flat', ['a', 'b']),
      ('trip', ['a', 'b', 'c']),
    ]) {
      await sl<Box<GroupModel>>().put(
        group,
        GroupModel(
          id: group,
          name: group == 'flat' ? 'Flatmates' : 'Goa trip',
          createdBy: 'a',
          createdAt: day,
          updatedAt: day,
          typeValue: 'home',
          currency: 'INR',
        ),
      );
      for (final person in people) {
        await sl<Box<GroupMemberModel>>().put(
          '$group $person',
          GroupMemberModel(
            id: '$group $person',
            groupId: group,
            userId: person,
            roleValue: person == 'a' ? 'admin' : 'member',
            joinedAt: day,
            updatedAt: day,
          ),
        );
      }
    }
  });

  testWidgets('quick add splits an expense and keeps it for the sync', (
    tester,
  ) async {
    await openApp(tester, '/add-expense-wizard');
    for (final key in ['9', '0']) {
      await tester.tapOn(key);
    }
    await tester.tapOn('Next');
    await tester.tapOn('Personal');
    await tester.tapOn('Flatmates');
    await tester.tapOn('Flatmates');
    await tester.tapOn('Goa trip');
    await tester.fill('What is this for?', 'Boat');
    await tester.tapOn('NEXT');

    expect(find.text('Member 3'), findsOneWidget);
    expect(find.textContaining('30.00'), findsNWidgets(3));

    await tester.tapOn(find.textContaining('Paid by'));
    await tester.tapOn(find.text('Asha'));
    expect(find.text('Paid by Asha'), findsOneWidget);

    await tester.tapOn('SAVE');
    final payload = sl<Box<SyncMutationModel>>().values.single.payload;
    expect(payload['p_group_id'], 'trip');
    expect(payload['p_description'], 'Boat');
    expect((payload['p_payers'] as List).single['user_id'], 'b');
    expect((payload['p_splits'] as List).map((s) => s['computed_amount']), [
      30,
      30,
      30,
    ]);
    expect(tester.takeException(), isNull);
    await closeApp(tester);
  });

  testWidgets('a group shows who owes what and takes expenses', (tester) async {
    await openApp(tester, '/groups');
    await tester.tapOn('Goa trip');
    await tester.tapOn(find.byType(FloatingActionButton).last);
    await tester.fill('What was this for?', 'Dinner');
    await tester.fill('Amount (INR)', '60');
    await tester.tapOn('Save Expense');
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Paid by You'), findsOneWidget);
    expect(find.text('You owe ₹20.00'), findsOneWidget);

    // Editing keeps what was entered, and deleting asks first.
    await tester.tapOn('Dinner');
    await tester.fill('What was this for?', 'Late dinner');
    await tester.tapOn('Exact Amounts');
    await tester.tapOn('Equally');
    await tester.tapOn('Save Changes');
    expect(find.text('Late dinner'), findsOneWidget);

    await tester.tapOn('Balances');
    expect(find.text('You owe Asha ₹20.00'), findsOneWidget);
    await tester.tapOn('Settle Up');
    expect(find.text('Pay with UPI'), findsOneWidget);
    await tester.tapOn('Cancel');

    await tester.tapOn('Members');
    expect(find.text('Asha'), findsOneWidget);
    await tester.tapOn(find.byTooltip('Invite Members'));
    // The bottom bar once covered this button and took the tap.
    await tester.tapOn('Generate Link');
    expect(AppRouter.router.state.uri.path, '/groups/trip');
    expect(find.text('Error'), findsOneWidget, reason: 'there is no server');
    await tester.tapOn('OK');
    await tester.tapOn(find.byTooltip('Group Settings'));
    expect(tester.takeException(), isNull);
    await closeApp(tester);
  });
}
