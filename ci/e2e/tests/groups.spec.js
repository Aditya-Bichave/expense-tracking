// @ts-check
const { test, expect } = require('../helpers/app');
const { signIn, USER } = require('../helpers/supabase');

test.describe('Groups @flow:groups', () => {
    const name = (app) => app.page.getByRole('textbox').first();

    const create = async (app, answers) => {
        const requests = await signIn(app, answers);
        await app.go('/groups/create');
        await app.see('Create New Group');
        await app.fill(name(app), 'Goa trip');
        await app.tap('Create Group');
        await app.see('Goa trip TRIP');
        return requests;
    };
    const open = async (app, answers) => {
        const requests = await create(app, answers);
        await app.tap(/Goa trip/);
        await app.see('heading "Goa trip"');
        return requests;
    };

    test('an empty list leads to the form', async ({ app }) => {
        await app.open('/groups');
        await app.see('No groups yet.');
        await app.tap('Create one');
        await app.see('Create New Group');
    });

    test('a group needs a name', async ({ app }) => {
        await app.open('/groups/create');
        await app.tap('Create Group');
        await app.see('Please enter a name');
    });

    test('a group needs someone who is signed in', async ({ app }) => {
        await app.open('/groups/create');
        await app.see('Create New Group');
        await app.fill(name(app), 'Goa trip');
        await app.tap('Create Group');
        await app.see('You must be logged in to create a group.');
    });

    test('creating one stores it and sends it', async ({ app }) => {
        const requests = await create(app);
        await expect
            .poll(() => requests.find((r) => r.method === 'POST' && r.path.endsWith('/groups'))?.body)
            .toMatchObject({ name: 'Goa trip', created_by: USER.id });
    });

    test('creating one of another type and currency', async ({ app }) => {
        const requests = await signIn(app);
        await app.go('/groups/create');
        await app.see('Create New Group');
        await app.fill(name(app), 'Flatmates');
        await app.choose(/^Group Type/, /home/i);
        await app.choose(/^Currency/, /INR/);
        await app.tap('Create Group');
        await app.see('Flatmates HOME');
        await expect
            .poll(() => requests.find((r) => r.method === 'POST' && r.path.endsWith('/groups'))?.body)
            .toMatchObject({ type: 'home', currency: 'INR' });
    });

    test('a new group is settled up and has one member', async ({ app }) => {
        await open(app);
        await app.see('You are settled up', 'No expenses yet.');
        await app.press(app.page.getByRole('tab', { name: 'Members' }));
        await app.see('You Admin');
    });

    test('balances come from the server', async ({ app }) => {
        await open(app, {
            '/simplify-debts': {
                status: 200,
                json: {
                    my_net_balance: -20,
                    simplified_debts: [
                        {
                            from_user_id: USER.id,
                            to_user_id: 'asha',
                            amount: 20,
                            from_user_name: 'Me',
                            to_user_name: 'Asha',
                            to_user_upi: 'asha@upi',
                        },
                    ],
                    members: [
                        { user_id: USER.id, user_name: 'Me' },
                        { user_id: 'asha', user_name: 'Asha' },
                    ],
                },
            },
        });
        await app.see('You owe $20.00');
        await app.press(app.page.getByRole('tab', { name: 'Balances' }));
        await app.see('You owe Asha $20.00');
        await app.tap('Settle Up');
        await app.see('Asha');
        await app.tapExact('Cancel');
        await app.see('You owe Asha $20.00');
    });

    test('balances that cannot be loaded can be tried again', async ({ app }) => {
        await open(app, { '/simplify-debts': { status: 500, json: { message: 'down' } } });
        await app.press(app.page.getByRole('tab', { name: 'Balances' }));
        await app.see('Try again');
    });

    /** Opens the expense form and fills it. The fields have no names. */
    const startExpense = async (app, title, amount) => {
        await app.tapExact('Add Expense');
        await app.see('What was this for?');
        await app.fill(app.page.getByRole('textbox').nth(0), title);
        await app.fill(app.page.getByRole('textbox').nth(1), amount);
    };
    const addDinner = async (app) => {
        await startExpense(app, 'Dinner', '60');
        await app.tap('Save Expense');
        await app.see('Dinner Paid by You $60.00');
    };

    test('adding an expense stores it and sends it', async ({ app }) => {
        const requests = await open(app);
        await addDinner(app);
        const sent = (/** @type {string} */ table) =>
            requests.find((r) => r.method === 'POST' && r.path.endsWith(table))?.body;
        await expect.poll(() => sent('/expenses')).toMatchObject({ title: 'Dinner', amount: 60 });
        await expect
            .poll(() => sent('/expense_splits'))
            .toMatchObject([{ user_id: USER.id, amount: 60, split_type: 'equal' }]);
    });

    test('an expense needs a title and an amount', async ({ app }) => {
        await open(app);
        await app.tapExact('Add Expense');
        await app.see('What was this for?');
        await app.tap('Save Expense');
        await app.see(/\[invalid\]|Please|Enter/, 'Save Expense');
    });

    test('exact amounts must add up', async ({ app }) => {
        await open(app);
        await startExpense(app, 'Dinner', '60');
        await app.press(app.page.getByRole('radio', { name: 'Exact Amounts' }));
        await app.see('radio "Exact Amounts" [checked]');
        await app.tap('Save Expense');
        await app.see('Split amounts do not equal total amount');
        await app.fill(app.page.getByRole('textbox').last(), '60');
        await app.tap('Save Expense');
        await app.see('Dinner Paid by You $60.00');
    });

    test('changing an expense', async ({ app }) => {
        await open(app);
        await addDinner(app);
        await app.tap(/^Dinner/);
        await app.see('Edit Expense');
        await app.fill(app.page.getByRole('textbox').nth(0), 'Late dinner');
        await app.tap('Save Changes');
        await app.see('Late dinner Paid by You $60.00');
    });

    test('deleting an expense, after thinking twice', async ({ app }) => {
        await open(app);
        await addDinner(app);
        await app.tap(/^Dinner/);
        await app.see('Edit Expense');
        const bin = app.page.getByRole('button').nth(1);
        await app.press(bin);
        await app.see('Are you sure you want to delete this expense?');
        await app.tapExact('Cancel');
        await app.see('Save Changes');
        await app.press(bin);
        await app.tapExact('Delete');
        await app.see('No expenses yet.');
    });

    test('renaming a group', async ({ app }) => {
        await open(app);
        await app.tap('Group Settings');
        await app.tap('Edit Group');
        await app.see('Save Changes');
        await app.fill(name(app), 'Goa again');
        await app.tap('Save Changes');
        await app.go('/groups');
        await app.see('Goa again TRIP');
    });

    test('inviting someone', async ({ app }) => {
        const requests = await open(app, {
            '/create-invite': { status: 200, json: { invite_url: 'https://spend.example/join/abc' } },
        });
        await app.tap('Invite Members');
        await app.see('Expires In', 'Usage Limit');
        await app.tap('Generate Link');
        await app.see('Invite link copied to clipboard');
        await expect
            .poll(() => app.page.evaluate(() => navigator.clipboard.readText()))
            .toBe('https://spend.example/join/abc');
        expect(requests.filter((r) => r.path.endsWith('/create-invite'))).toHaveLength(1);
    });

    test('deleting a group, after thinking twice', async ({ app }) => {
        await open(app);
        await app.tap('Group Settings');
        await app.tapExact('Delete Group');
        await app.tapExact('Cancel');
        await app.see('heading "Goa trip"');
        await app.tap('Group Settings');
        await app.tapExact('Delete Group');
        await app.press(app.button(/^Delete/).last());
        await app.see('No groups yet.');
    });
});
