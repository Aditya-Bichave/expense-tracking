// @ts-check
const { test, expect } = require('../helpers/app');

test.describe('Dashboard and getting around @flow:dashboard', () => {
    test('loads without errors and draws the app', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Safe to spend today');
        await expect(app.page.locator('canvas').first()).toBeAttached();
    });

    test('balance, income and spending of the month', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Balance $10,713.51', 'In · Mar $2,950.00', 'Out · Mar $446.99', '68 percent of this month’s money left');
    });

    test('the latest entries, and opening one', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Grocery Run Groceries • 3/15/2027 - $75.40', 'Paycheck Salary • 3/11/2027 + $2,500.00');
        await app.tap(/^Gas Refill/);
        await app.see('Edit Transaction', 'button "Transport"');
    });

    test('budgets and goals with what is left', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Groceries, $226.00 left 44', 'Dining Out, $152.75 left 24', 'New Laptop, $950.00 to go 37');
    });

    for (const [name, route, text] of [
        [/^Safe to spend/, '/savings-lab', 'Savings score'],
        ['Spend', '/add-expense-wizard', 'Enter Amount'],
        ['Split', '/groups', 'No groups yet.'],
        ['Save', '/plan/add_goal', 'Goal Name'],
        ['Lab', '/savings-lab', 'Savings score'],
        [/^Analysis/, '/analysis', 'Where it went'],
        [/^On the go/, '/plan', 'Overall Monthly Spending'],
        ['See all', '/transactions', 'Weekly Groceries'],
    ]) {
        test(`"${name}" leads to ${route}`, async ({ app }) => {
            await app.open('/dashboard');
            const exact = typeof name === 'string';
            await app.press(app.button(name, { exact }).first());
            await app.see(text);
        });
    }

    test('the no-spend challenge can be made harder and easier', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Challenge done: 3 no-spend days');
        for (const goal of [4, 5, 6, 7]) {
            await app.tap('Aim for more days');
            await app.see(`3 of ${goal} no-spend days`);
        }
        // A week has no more days.
        await expect(app.button('Aim for more days')).toBeDisabled();
        for (const goal of [6, 5, 4]) {
            await app.tap('Aim for fewer days');
            await app.see(`3 of ${goal} no-spend days`);
        }
        await app.tap('Aim for fewer days');
        await app.see('Challenge done: 3 no-spend days');
    });

    test('every tab', async ({ app }) => {
        await app.open('/dashboard');
        await app.tapExact('Activity');
        await app.see('Weekly Groceries');
        await app.tapExact('Plan');
        await app.see('tab "Goals"');
        await app.tapExact('Home');
        await app.see('Safe to spend today');
        await app.tapExact('Add Transaction');
        await app.see('Amount');
    });

    for (const [name, text] of [
        ['Groups', 'No groups yet.'],
        ['Accounts', 'Total Assets: $10,713.51'],
        ['Recurring', 'Netflix Subscription'],
        ['Settings', 'Data Management'],
        ['Analysis', 'Where it went'],
        ['Savings Lab', 'Savings score'],
        ['Pro', 'Find the money you’re leaking'],
    ]) {
        test(`More leads to ${name}`, async ({ app }) => {
            await app.open('/transactions');
            await app.tapExact('More', name);
            await app.see(text);
        });
    }

    for (const [route, text] of [
        ['/transactions', 'Weekly Groceries'],
        ['/settings', 'Data Management'],
        ['/groups', 'No groups yet.'],
    ]) {
        test(`a link to ${route} works`, async ({ app }) => {
            await app.open('/dashboard');
            await app.go(route);
            await app.see(text);
            await app.at(route);
        });
    }

    test('back and forward in the browser', async ({ app }) => {
        await app.open('/dashboard');
        await app.go('/accounts');
        await app.see('Total Assets');
        await app.page.evaluate(() => window.history.back());
        await app.see('Safe to spend today');
        await app.page.evaluate(() => window.history.forward());
        await app.see('Total Assets');
    });

    for (const [route, text] of [
        ['/transactions/edit/gone', 'This item could not be found.'],
        ['/transactions/transaction_detail/gone', 'Transaction not found or deleted.'],
        ['/plan/edit_budget/gone', 'This item could not be found.'],
        ['/plan/budget_detail/gone', 'Budget not found.'],
        ['/plan/edit_goal/gone', 'This item could not be found.'],
        ['/plan/goal_detail/gone', 'Goal not found.'],
        ['/plan/manage_categories/edit_category/gone', 'This item could not be found.'],
        ['/recurring/edit_recurring/gone', 'This item could not be found.'],
        ['/groups/gone/edit', 'Unable to load this group for editing.'],
    ]) {
        test(`an old link to ${route} says it is gone`, async ({ app }) => {
            app.expectErrors(/gone not found/);
            await app.open(route);
            await app.see(text, 'button "Back"');
        });
    }

    test('an unknown address says so', async ({ app }) => {
        await app.open('/dashboard');
        await app.go('/nowhere');
        await app.see('Page Not Found');
    });
});
