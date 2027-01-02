// @ts-check
const { test, expect } = require('../helpers/app');

test.describe('Reports, analysis and savings @flow:reports', () => {
    const report = '/dashboard/spending_category';

    test('spending by category', async ({ app }) => {
        await app.open(report);
        await app.see('row "Groceries $174.00 38.9%"', 'row "Subscriptions $14.99 3.4%"');
    });

    test('spending over time', async ({ app }) => {
        await app.open('/dashboard/spending_time');
        await app.see('3/8/2027 $98.60', '3/15/2027 $75.40');
    });

    test('income against expenses', async ({ app }) => {
        await app.open('/dashboard/income_expense');
        await app.see('row "Mar 2027 $2,950.00 $446.99 $2,503.01"');
    });

    test('budget performance', async ({ app }) => {
        await app.open('/dashboard/budget_performance');
        await app.see('row "Dining Out $200.00 $47.25 $152.75 76.4%"', 'row "Groceries $400.00 $174.00 $226.00 56.5%"');
    });

    test('goal progress, with the pace', async ({ app }) => {
        await app.open('/dashboard/goal_progress');
        await app.see(/New Laptop Target: 6\/15\/2027 37% Saved: \$550\.00/, /Hawaii Trip Fund .*40%/);
        await app.tap('Show Pacing');
        await app.see('Hide Pacing');
    });

    test('a bar chart instead of a pie', async ({ app }) => {
        await app.open(report);
        await app.tap('Show Bar Chart');
        await app.see('Show Pie Chart', 'row "Groceries $174.00 38.9%"');
    });

    for (const [route, button] of [
        [report, 'Compare Period'],
        ['/dashboard/income_expense', 'Compare Period'],
        ['/dashboard/budget_performance', 'Compare to Previous Period'],
    ]) {
        test(`a comparison in ${route.split('/').pop()}`, async ({ app }) => {
            await app.open(route);
            await app.see(button, '$');
            const columns = () => app.page.getByRole('columnheader').count();
            const [figures, headers] = [(await app.screen()).split('$').length, await columns()];
            await app.tap(button);
            await expect
                .poll(async () => (await app.screen()).split('$').length !== figures || (await columns()) > headers)
                .toBe(true);
        });
    }

    test('a comparison in spending_time', async ({ app }) => {
        await app.open('/dashboard/spending_time');
        await app.see('3/2/2027 $14.99');
        await app.tap('Compare Period');
        // The earlier period is only drawn, so its figures cannot be read here.
        await app.see('Hide Comparison', '3/2/2027 $14.99');
        await app.tap('Hide Comparison');
        await app.see('Compare Period');
    });

    test('spending by week and by month', async ({ app }) => {
        await app.open('/dashboard/spending_time');
        await app.choose('Change Granularity', 'Monthly');
        await app.see('$446.99');
        await app.choose('Change Granularity', 'Weekly');
        await app.gone('$446.99');
        await app.choose('Change Granularity', 'Daily');
        await app.see('3/8/2027 $98.60');
    });

    test('income and expenses by year', async ({ app }) => {
        await app.open('/dashboard/income_expense');
        await app.choose('Change Period Aggregation', 'Yearly');
        await app.see('row "2027 $2,950.00 $446.99 $2,503.01"');
    });

    test('a filter by account, then clearing it', async ({ app }) => {
        await app.open(report);
        await app.tap('Filters');
        await app.tap('All Accounts');
        await app.press(app.page.getByRole('checkbox', { name: 'Cash Wallet' }));
        await app.tapExact('OK');
        await app.tap('Apply Filters');
        await app.gone('Groceries $174.00');
        await app.see('row "Food $5.25');
        await app.tap(/^Filters/);
        await app.tap('Clear All');
        await app.see('Groceries $174.00');
    });

    test('a filter by category', async ({ app }) => {
        await app.open(report);
        await app.tap('Filters');
        await app.tap('All Categories');
        await app.press(app.page.getByRole('checkbox', { name: 'Food' }));
        await app.tapExact('OK');
        await app.tap('Apply Filters');
        await app.gone('Groceries');
        await app.see('row "Food $47.25 100.0%"');
    });

    test('a kind without entries', async ({ app }) => {
        await app.open(report);
        await app.tap('Filters');
        await app.choose('Transaction Type', 'Income Only');
        await app.tap('Apply Filters');
        await app.see('No spending data for this period.');
    });

    for (const name of ['spending_category', 'spending_time', 'income_expense', 'budget_performance', 'goal_progress']) {
        test(`exporting ${name}`, async ({ app }) => {
            await app.open(`/dashboard/${name}`);
            const download = app.page.waitForEvent('download');
            await app.tap('Export Report');
            await app.press(app.page.getByRole('menuitem', { name: /CSV/ }));
            expect((await download).suggestedFilename()).toMatch(/\.csv$/);
        });
    }

    test('from a day to its entries', async ({ app }) => {
        await app.open('/dashboard/spending_time');
        await app.tap(/^3\/8\/2027/);
        await app.see('Weekly Groceries');
        await app.gone('Coffee');
    });

    test('analysis: where it went, and the month before', async ({ app }) => {
        await app.open('/analysis');
        await app.see('March 2027', 'Groceries took 39%', 'Most on March 8: $98.60', '$422.96 less than by this day last month');
        await app.tap('Earlier month');
        await app.see('February 2027', 'Rent took');
        await app.tap('Later month');
        await app.see('March 2027');
    });

    test('analysis: what is part of Pro leads there', async ({ app }) => {
        await app.open('/analysis');
        await app.tapExact('Deep');
        await app.see('What keeps growing');
        await app.tap('See Pro');
        await app.see('Tracking is free, always.');
    });

    test('savings lab: the score, and the way to Pro', async ({ app }) => {
        await app.open('/savings-lab');
        await app.see('Savings score 100 out of 100', 'Round-ups: $43.01');
        await app.tap('See Pro');
        await app.see('Tracking is free, always.');
    });

    test('the plans compared', async ({ app }) => {
        await app.open('/upgrade');
        await app.see('Hidden subscription finder Not included Included', 'Groups and splitting Included Included');
    });
});
