# E2E Flow Inventory

The catalogue of user-facing journeys in this app, what covers each, and what is
still open. A "flow" here means a sequence a real user performs across more than
one screen or bloc — not a single page render.

Two layers cover flows, and they are not interchangeable:

| Layer | Location | Runs under | Counts toward Dart coverage |
| :--- | :--- | :--- | :--- |
| **Dart flow tests** | `test/integration/*_flow_test.dart` | `flutter test` | **Yes** |
| **Playwright** | `ci/e2e/tests/*.spec.js` | real web build | No |

Dart flow tests exercise real blocs over mocked repositories, so they catch
wiring bugs *and* pay for themselves in coverage. Playwright drives the built
app as a person would, with its real storage and a stand-in for the server.
[E2E_TEST_CASES](E2E_TEST_CASES.md) lists its cases.

Flow test conventions are in [TEST_AUTHORING_SPEC](TEST_AUTHORING_SPEC.md) §7.

---

## A. Onboarding & identity

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| A1 | First launch → initial setup → dashboard | `/setup` → `/dashboard` | covered (`auth.spec.js`) |
| A2 | Email login → OTP verify → dashboard | `login_page` → `verify_otp_page` → dashboard | covered (`auth.spec.js`) |
| A3 | Login failure → error surfaced → retry | `login_page` | covered (`auth.spec.js`) |
| A4 | Profile setup after first sign-in | `profile_setup_page` → dashboard | open |
| A5 | App lock → biometric/PIN → unlock | `lock_screen` | open |
| A6 | Sign out → returns to login, state cleared | `settings_page` → `login_page` | covered (`auth.spec.js`) |
| A7 | Deep link / magic-link callback resolves to the right route | `/login-callback` | partial (`router_redirect_test.dart`) |

## B. Transactions (the core loop)

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| B1 | Add expense → appears in list → totals update | add/edit txn → txn list → dashboard | covered (`transactions.spec.js`) |
| B2 | Add income → balance and dashboard reflect it | add/edit txn → dashboard | covered (`transactions.spec.js`) |
| B3 | Edit an existing transaction → list reflects the edit | txn detail → add/edit → list | covered (`transactions.spec.js`) |
| B4 | Delete a transaction → removed, totals recomputed | txn detail → list | covered (`transactions.spec.js`) |
| B5 | Add-expense wizard, full multi-step path | `add_expense_wizard_page` | covered (`transactions.spec.js`) |
| B6 | Wizard back-navigation preserves entered data | `add_expense_wizard_page` | covered (`transactions.spec.js`) |
| B7 | Filter + sort the transaction list | `transaction_list_page` | covered (`transactions.spec.js`) |
| B8 | Validation: empty amount, zero, negative, missing category | add/edit txn | covered (`transactions.spec.js`) |

## C. Accounts

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| C1 | Create asset account → appears in list | add/edit account → account list | covered (`accounts_flow_test.dart`, `accounts.spec.js`) |
| C2 | Create liability account → balance sign handled | add/edit account → list | open |
| C3 | Edit account → transactions re-associate correctly | add/edit account | covered (`accounts.spec.js`) |
| C4 | Delete account with existing transactions → guarded | account list | covered (`accounts.spec.js`) |

## D. Budgets & categories

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| D1 | Create budget → detail shows spend vs limit | add/edit budget → budget detail | covered (`plan.spec.js`) |
| D2 | Spend against a budget → progress/over-budget state | txn add → budget detail | covered (`plan.spec.js`) |
| D3 | Edit budget period → recalculated window | add/edit budget | partial (`budgets_flow_test.dart` covers the edit round-trip) |
| D4 | Create custom category → selectable in txn entry | add/edit category → add txn | covered (`plan.spec.js`) |
| D5 | Rename/recolour category → propagates to list and reports | category management | open |
| D6 | Delete category → transactions fall back to uncategorized | category management | open |

## E. Goals

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| E1 | Create goal → appears with 0% progress | add/edit goal → goals tab | covered (`goals_flow_test.dart`, `plan.spec.js`) |
| E2 | Log a contribution → progress advances | goal detail | covered (`plan.spec.js`) |
| E3 | Contribution completes the goal → achieved state | goal detail | covered (`plan.spec.js`) |
| E4 | Edit target amount → progress recomputed | add/edit goal | partial (`goals_flow_test.dart` covers the edit round-trip) |
| E5 | Delete goal → contributions handled | goal detail | open |

## F. Groups & splitting

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| F1 | Create group → appears in group list | `create_group_page` → `group_list_page` | covered (`groups_flow_test.dart`, `groups.spec.js`) |
| F2 | Edit group metadata | `create_group_page` (edit mode) | covered (`groups.spec.js`) |
| F3 | Invite a member → invite artifact generated | group detail → invite sheet | covered (`groups.spec.js`) |
| F4 | Add a group expense with equal split | `add_group_expense_page` → group detail | covered (`groups.spec.js`) |
| F5 | Unequal / percentage / share split | `add_group_expense_page` | partial (`groups.spec.js`: exact amounts) |
| F6 | Balances recomputed after a group expense | group detail | partial (`groups.spec.js`: balances as the server sends them) |
| F7 | Settle up between two members | settlements | open |
| F8 | Leave / remove member → balances guarded | group detail | open |

## G. Recurring transactions

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| G1 | Create recurring rule → listed with next-due date | add/edit rule → rule list | covered (`recurring.spec.js`) |
| G2 | Rule fires → generates a transaction | rule list → txn list | open |
| G3 | Pause / resume a rule | rule list | covered (`recurring.spec.js`) |
| G4 | Edit cadence → next-due recomputed | add/edit rule | partial (`recurring.spec.js`: the new cadence, not the next date) |
| G5 | Delete rule → future occurrences stop | rule list | covered (`recurring.spec.js`) |

## H. Reports

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| H1 | Spending by category, with date-range change | `spending_by_category_page` | covered (`reports.spec.js`) |
| H2 | Spending over time, granularity switch | `spending_over_time_page` | covered (`reports.spec.js`) |
| H3 | Income vs expense comparison | `income_vs_expense_page` | covered (`reports.spec.js`) |
| H4 | Budget performance report | `budget_performance_page` | covered (`reports.spec.js`) |
| H5 | Goal progress report | `goal_progress_page` | covered (`reports.spec.js`) |
| H6 | Empty-data state for every report | report shell | open |

## I. Settings, data & sync

| # | Flow | Screens | Status |
| :--- | :--- | :--- | :--- |
| I1 | Change theme / UI mode / palette → applied app-wide | `settings_page` | covered (`settings.spec.js`) |
| I2 | Change currency → amounts reformat | `settings_page` | open |
| I3 | Export data (CSV / PDF) | settings export | covered (`reports.spec.js`) |
| I4 | Import / restore backup | settings | covered (`settings.spec.js`) |
| I5 | Offline write → queued in outbox → syncs on reconnect | core/sync | open |
| I6 | Sync conflict resolution | core/sync | open |

---

## Coverage added in the initial flow-test pass

Three Dart flow tests were added, each driving real blocs over mocked
repositories and asserting the terminal side effect:

| File | Flows | Cases |
| :--- | :--- | ---: |
| `test/integration/goals_flow_test.dart` | E1, E4, plus list load/error/reset and data-change fan-in | 10 |
| `test/integration/accounts_flow_test.dart` | C1, C3, plus form validation and save-failure paths | 6 |
| `test/integration/budgets_flow_test.dart` | D1, D3, plus form validation, abandon, and list error | 8 |

Each file follows the same shape: a minimal `GoRouter` with only the routes the
flow needs, the real feature bloc registered in `GetIt`, mocked use cases, and a
`verify()` on the use case capturing exactly what the user typed.

Two determinism notes worth carrying into the next flow test:

- When an event is dispatched to a bloc **from outside the widget tree**, a
  single `pumpAndSettle()` returns before the emitted state reaches the frame.
  Wrap the dispatch in `tester.runAsync` and await a condition on
  `bloc.stream` — never a fixed delay. See `pumpFlow` in `goals_flow_test.dart`.
- Submit buttons at the bottom of a scroll view need `tester.ensureVisible`
  first. A plain `tap()` on an off-screen widget **warns and silently misses**
  rather than failing, which reads as "the handler never ran".

## How to use this file

1. Pick an `open` row from the highest-traffic section you have budget for
   (B and D are the core loop; A is the gate everything else sits behind).
2. Write the flow test per [TEST_AUTHORING_SPEC](TEST_AUTHORING_SPEC.md) §7.
3. Flip the row to `covered` and name the test file in the Status cell.

`partial` means a test exists that touches the flow but does not assert the
terminal side effect, or covers only the happy path. Those are worth upgrading
before writing something new — the setup cost is already paid.
