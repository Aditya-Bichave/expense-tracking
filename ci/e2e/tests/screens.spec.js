// @ts-check
const { test } = require('../helpers/app');

/** Every screen that needs no id, with something only it shows. */
const SCREENS = {
    '/dashboard': 'Safe to spend today',
    '/transactions': 'Weekly Groceries',
    '/transactions/add': 'Date & Time',
    '/add-expense-wizard': 'Enter Amount',
    '/accounts': 'Total Assets',
    '/accounts/add_account': 'Initial Balance',
    '/plan': 'Overall Monthly Spending',
    '/plan/add_budget': 'Budget Name',
    '/plan/add_goal': 'Goal Name',
    '/plan/manage_categories': 'Manage Categories',
    '/plan/manage_categories/add_category': 'Parent Category',
    '/recurring': 'Netflix Subscription',
    '/recurring/add_recurring': 'Add Recurring Rule',
    '/groups': 'No groups yet.',
    '/groups/create': 'Create New Group',
    '/dashboard/spending_category': 'Spending by Category',
    '/dashboard/spending_time': 'Spending Over Time',
    '/dashboard/income_expense': 'Income vs Expense',
    '/dashboard/budget_performance': 'Budget Performance',
    '/dashboard/goal_progress': 'Goal Progress',
    '/analysis': 'Where it went',
    '/savings-lab': 'Savings score',
    '/upgrade': 'Tracking is free, always.',
    '/new-password': 'At least 8 characters',
    '/settings': 'Data Management',
    '/settings/trash_bin': 'Nothing in the trash',
    '/settings/about': 'Open source licences',
};

test.describe('Every screen @flow:screens', () => {
    const tour = async (app) => {
        for (const [route, text] of Object.entries(SCREENS)) {
            await app.go(route);
            await app.see(text);
            await app.at(route);
        }
    };

    for (const brightness of ['Light', 'Dark']) {
        test(`opens on a phone in ${brightness.toLowerCase()} colours`, async ({ app }) => {
            await app.open('/settings');
            await app.choose('Select Brightness Mode', brightness);
            await app.see(`Brightness Mode ${brightness}`);
            await tour(app);
        });
    }

    test('opens in a wide window', async ({ app }) => {
        await app.page.setViewportSize({ width: 1280, height: 1400 });
        await app.open('/dashboard');
        await tour(app);
    });
});
