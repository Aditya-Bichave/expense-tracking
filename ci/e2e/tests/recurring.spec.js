// @ts-check
const { test } = require('../helpers/app');

test.describe('Recurring entries @flow:recurring', () => {
    const fillIn = async (app, { description, amount, category }) => {
        await app.fill('Description', description);
        await app.fill('Amount', amount);
        await app.tapExact('Select Category');
        await app.tapExact(category);
        await app.choose('Select Account', 'Cash Wallet');
    };

    test('the list with the next dates', async ({ app }) => {
        await app.open('/recurring');
        await app.see(
            /Salary Next: 4\/15\/2027 • Repeats monthly \+ \$2,500\.00/,
            /Rent Next: 4\/1\/2027 • Repeats monthly - \$850\.00/,
            /Netflix Subscription Next: 4\/1\/2027 • Repeats monthly - \$14\.99/,
        );
    });

    test('adding an expense', async ({ app }) => {
        await app.open('/recurring/add_recurring');
        await fillIn(app, { description: 'Gym', amount: '30', category: 'Entertainment' });
        await app.tapExact('Save');
        await app.see(/Gym Next: .* Repeats monthly - \$30\.00/);
    });

    test('adding income', async ({ app }) => {
        await app.open('/recurring/add_recurring');
        await app.tapExact('Income');
        await fillIn(app, { description: 'Rent from flat', amount: '400', category: 'Other Income' });
        await app.tapExact('Save');
        await app.see(/Rent from flat Next: .* \+ \$400\.00/);
    });

    test('an empty form is not saved', async ({ app }) => {
        await app.open('/recurring/add_recurring');
        await app.tapExact('Save');
        await app.see('Please enter a valid, positive amount.', 'Add Recurring Rule');
    });

    for (const [frequency, text] of [
        ['Daily', 'Repeats daily'],
        ['Weekly', 'Repeats weekly'],
        ['Yearly', 'Repeats yearly'],
    ]) {
        test(`repeating ${frequency.toLowerCase()}`, async ({ app }) => {
            await app.open('/recurring/add_recurring');
            await app.choose(/^Frequency/, frequency);
            await fillIn(app, { description: 'Gym', amount: '30', category: 'Entertainment' });
            await app.tapExact('Save');
            await app.see(/Gym Next/, text);
        });
    }

    test('ending after a number of times', async ({ app }) => {
        await app.open('/recurring/add_recurring');
        await app.choose(/^Ends/, 'After a number of times');
        await fillIn(app, { description: 'Course', amount: '30', category: 'Entertainment' });
        await app.fill('Number of Occurrences', '12');
        await app.tapExact('Save');
        await app.see(/Course Next/);
        await app.page.getByRole('group', { name: /^Course/ }).click({ position: { x: 120, y: 20 } });
        await app.see('Edit Recurring Rule', 'After a number of times');
    });

    test('pausing and resuming', async ({ app }) => {
        await app.open('/recurring');
        // The order of the list is not fixed.
        const rent = app.page.getByRole('group', { name: /^Rent/ });
        await app.press(rent.getByRole('button'));
        await app.see(/Rent Paused/);
        await app.press(rent.getByRole('button'));
        await app.see(/Rent Next: 4\/1\/2027/);
    });

    test('editing one', async ({ app }) => {
        await app.open('/recurring');
        await app.page.getByRole('group', { name: /^Netflix/ }).click({ position: { x: 120, y: 20 } });
        await app.see('Edit Recurring Rule');
        await app.fill('Amount', '19.99');
        await app.tapExact('Save');
        await app.see(/Netflix Subscription Next.* - \$19\.99/);
    });

    test('repeating it more often', async ({ app }) => {
        await app.open('/recurring');
        await app.see(/Netflix.*Repeats monthly/);
        await app.page.getByRole('group', { name: /^Netflix/ }).click({ position: { x: 120, y: 20 } });
        await app.see('Edit Recurring Rule');
        await app.choose('Frequency', 'Weekly');
        await app.see('Frequency Weekly');
        await app.tapExact('Save');
        await app.see(/Netflix.*Repeats weekly/);
    });

    test('deleting one, after thinking twice', async ({ app }) => {
        await app.open('/recurring');
        await app.see('Netflix');
        await app.swipe(/^Netflix/);
        await app.see('Are you sure you want to delete the recurring rule');
        await app.tapExact('Cancel');
        await app.see('Netflix', 'Add Recurring Transaction');
        await app.swipe(/^Netflix/);
        await app.tapExact('Delete');
        await app.see('Rent Next');
        await app.gone('Netflix');
    });
});
