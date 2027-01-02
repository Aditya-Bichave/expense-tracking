// @ts-check
const { test, expect } = require('../helpers/app');

test.describe('Transactions @flow:transactions', () => {
    const submit = 'Add Transaction';
    /** Fills in the form, all but the kind. */
    const enter = async (app, { title, amount, account = 'Cash Wallet', category }) => {
        await app.fill(/^Title/, title);
        await app.fill('Amount', amount);
        await app.choose('Select Account', account);
        await app.tap('Select Category');
        await app.tapExact(category);
        await app.see(`button "${category}"`, submit);
    };
    /** Opens the trash once the entry is off the account too, so it is saved. */
    const binned = async (app) => {
        await app.go('/accounts');
        await app.see('Cash Wallet Cash $68.25');
        await app.go('/settings/trash_bin');
    };
    /** The titles in the list, from top to bottom. */
    const titles = async (app, ...names) => {
        const screen = await app.screen();
        const place = (/** @type {string} */ name) => screen.indexOf(`"${name} `);
        return names.filter((name) => place(name) >= 0).sort((a, b) => place(a) - place(b));
    };

    test('the list shows account, date and amount of every entry', async ({ app }) => {
        await app.open('/transactions');
        await app.see(
            'Grocery Run Acc: Main Checking • Mar 15, 2027 10:12 AM $75.40',
            'Coffee Suggest: Food Acc: Cash Wallet',
            'Rent Payment Acc: Main Checking • Feb 15, 2027 10:12 AM $850.00',
            /Paycheck Acc: Main Checking .*\$2,500\.00/,
        );
    });

    test('adding an expense takes it off the account', async ({ app }) => {
        await app.open('/transactions/add');
        await enter(app, { title: 'Museum', amount: '12.50', category: 'Entertainment' });
        await app.tapExact(submit);
        await app.see(/Museum Acc: Cash Wallet.*Mar 17, 2027.*\$12\.50/);
        await app.go('/accounts');
        await app.see('Cash Wallet Cash $53.00', '$10,701.01');
    });

    test('adding income puts it on the account', async ({ app }) => {
        await app.open('/transactions/add');
        await app.tapExact('Income');
        await enter(app, { title: 'Birthday', amount: '100', category: 'Other Income' });
        await app.tapExact(submit);
        await app.see(/Birthday Acc: Cash Wallet.*\$100\.00/);
        await app.go('/accounts');
        await app.see('Cash Wallet Cash $165.50', '$10,813.51');
    });

    test('the dashboard follows a new expense', async ({ app }) => {
        await app.open('/transactions/add');
        await enter(app, { title: 'Museum', amount: '12.50', category: 'Entertainment' });
        await app.tapExact(submit);
        await app.see('Museum');
        await app.go('/dashboard');
        await app.see('Out · Mar $459.49', /Museum Entertainment • 3\/17\/2027 - \$12\.50/);
    });

    test('an empty form says what is missing', async ({ app }) => {
        await app.open('/transactions/add');
        await app.tapExact(submit);
        await app.see(
            'Please enter a value',
            'Enter amount',
            'Please select an account',
            'Please correct the errors in the form.',
        );
    });

    for (const amount of ['0', 'abc']) {
        test(`"${amount}" is no amount`, async ({ app }) => {
            await app.open('/transactions/add');
            await app.fill('Title / Description', 'Museum');
            await app.fill('Amount', amount);
            await app.tapExact(submit);
            await app.see('Please correct the errors in the form.', /textbox "Amount \*" \[invalid\]/);
        });
    }

    test('an entry opens with what was saved', async ({ app }) => {
        await app.open('/transactions');
        await app.tap(/^Grocery Run/);
        await app.see('Edit Transaction', 'Main Checking', 'Date & Time 3/15/2027', 'button "Groceries"');
        await app.field('Title / Description').focus();
        await expect(app.field('Title / Description')).toHaveValue('Grocery Run');
    });

    test('editing title, amount, account and notes', async ({ app }) => {
        await app.open('/transactions');
        await app.tap(/^Grocery Run/);
        await app.fill('Title / Description', 'Market');
        await app.fill('Amount', '80');
        await app.fill('Notes', 'With Sam');
        await app.choose(/^Account/, 'Cash Wallet');
        await app.tap('Update Transaction');
        await app.see('Transaction updated successfully!', /Market Acc: Cash Wallet.*\$80\.00/);
        await app.gone('Grocery Run');
        await app.tap(/^Market/);
        await app.field('Notes').focus();
        await expect(app.field('Notes')).toHaveValue('With Sam');
    });

    test('editing the category', async ({ app }) => {
        await app.open('/transactions');
        await app.tap(/^Movie Tickets/);
        await app.see('Edit Transaction');
        await app.tapExact('Entertainment');
        await app.tapExact('Shopping');
        await app.tap('Update Transaction');
        await app.see('updated successfully', /Movie Tickets[^\n]*\n\s*- button "Shopping"/);
    });

    test('an expense turned into income moves over', async ({ app }) => {
        await app.open('/transactions');
        await app.tap(/^Lunch with Friends/);
        await app.see('Edit Transaction');
        await app.tapExact('Income');
        await app.tap('Select Category');
        await app.tapExact('Salary');
        await app.tap('Update Transaction');
        await app.see(/Lunch with Friends[^\n]*\n\s*- button "Salary"/);
        await app.go('/accounts');
        await app.see('$10,797.51');
    });

    test('cancelling an edit changes nothing', async ({ app }) => {
        await app.open('/transactions');
        await app.tap(/^Grocery Run/);
        await app.fill('Title / Description', 'Market');
        await app.tapExact('Cancel');
        await app.see('Grocery Run');
        await app.gone('Market');
    });

    test('deleting an entry, then restoring it from the trash', async ({ app }) => {
        await app.open('/transactions');
        await app.see('Bus Fare');
        await app.swipe(/^Bus Fare/);
        await app.tapExact('Delete');
        await app.see('Coffee');
        await app.gone(/button "Bus Fare/);
        await binned(app);
        await app.see('Bus Fare');
        await app.tap('Show menu');
        await app.press(app.page.getByRole('menuitem', { name: 'Restore' }));
        await app.see('Nothing in the trash');
        await app.go('/transactions');
        await app.see('Bus Fare');
    });

    test('deleting an entry for good', async ({ app }) => {
        await app.open('/transactions');
        await app.see('Bus Fare');
        await app.swipe(/^Bus Fare/);
        await app.tapExact('Delete');
        await app.see('Coffee');
        await app.gone(/button "Bus Fare/);
        await binned(app);
        await app.see('Bus Fare');
        await app.tap('Show menu');
        await app.press(app.page.getByRole('menuitem', { name: /Delete/ }));
        await app.press(app.button(/^Delete/).last());
        await app.see('Nothing in the trash');
    });

    test('search by title, and clearing it', async ({ app }) => {
        await app.open('/transactions');
        await app.fill('Search', 'rent');
        await app.see('Rent Payment');
        await app.gone('Coffee');
        await app.tap('Clear Search');
        await app.see('Coffee');
    });

    test('search by category and by amount', async ({ app }) => {
        await app.open('/transactions');
        await app.fill('Search', 'transport');
        await app.gone('Coffee');
        await app.see('Gas Refill', 'Bus Fare', 'Parking Fee');
        await app.fill('Search', '98.6');
        await app.gone('Gas Refill');
        await app.see('Weekly Groceries');
    });

    test('a search without a result says so', async ({ app }) => {
        await app.open('/transactions');
        await app.fill('Search', 'zeppelin');
        await app.gone('Coffee');
        await app.see('No transactions');
    });

    test('sorting by amount, title and category', async ({ app }) => {
        await app.open('/transactions');
        const names = ['Bus Fare', 'Rent Payment', 'Coffee', 'Weekly Groceries'];
        await app.tapExact('Sort');
        await app.tapExact('Amount');
        await expect.poll(() => titles(app, ...names)).toEqual(['Rent Payment', 'Weekly Groceries', 'Coffee', 'Bus Fare']);
        await app.tapExact('Sort');
        await app.tapExact('Title');
        await expect.poll(async () => (await titles(app, ...names)).join()).toMatch(
            /^(Bus Fare,Coffee,Rent Payment,Weekly Groceries|Weekly Groceries,Rent Payment,Coffee,Bus Fare)$/,
        );
        await app.tapExact('Sort');
        await app.tapExact('Category');
        // None yet, Groceries, Rent, Transport.
        await expect.poll(() => titles(app, ...names)).toEqual(['Coffee', 'Weekly Groceries', 'Rent Payment', 'Bus Fare']);
    });

    test('filter by type', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Filter');
        await app.choose(/^Type/, 'Income Only');
        await app.tap('Apply Filters');
        await app.gone('Coffee');
        await app.see('Paycheck', 'Freelance Project');
    });

    test('filter by account', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Filter');
        await app.choose(/^Account/, 'Cash Wallet');
        await app.tap('Apply Filters');
        await app.gone('Rent Payment');
        await app.see('Coffee', 'Bus Fare', 'Parking Fee');
    });

    test('filter by category, then clear it', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Filter');
        await app.choose(/^Category/, 'Groceries');
        await app.tap('Apply Filters');
        await app.gone('Coffee');
        await app.see('Grocery Run', 'Weekly Groceries', 'More Groceries');
        await app.tap(/^Filter/);
        await app.tap('Clear All');
        await app.see('Coffee');
    });

    test('cancelling the filters changes nothing', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Filter');
        await app.choose(/^Type/, 'Income Only');
        await app.tapExact('Cancel');
        await app.see('Coffee', 'Paycheck');
    });

    test('the calendar shows the entries of a day', async ({ app }) => {
        await app.open('/transactions');
        await app.tap('Calendar View');
        await app.see('March 2027', 'No transactions on');
        await app.press(app.page.getByText(/\b15\b/).first());
        await app.see('Grocery Run');
        await app.gone('Coffee');
        await app.tap('List View');
        await app.see('Coffee');
    });

    test('several at once get a category', async ({ app }) => {
        await app.open('/transactions');
        await app.tap('Select Multiple');
        await app.see('Cancel Selection');
        await app.tap(/^Movie Tickets/, /^Bus Fare/, 'Categorize (2)');
        await app.tapExact('Shopping');
        await app.see(/Movie Tickets[^\n]*\n\s*- button "Shopping"/, /Bus Fare[^\n]*\n\s*- button "Shopping"/);
    });

    test('confirming a suggested category', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Confirm');
        await app.gone('Suggest: Food');
        await app.see(/Coffee[^\n]*\n\s*- button "Food"/);
    });

    test('changing a suggested category', async ({ app }) => {
        await app.open('/transactions');
        await app.tapExact('Change');
        await app.tapExact('Shopping');
        await app.see(/Coffee[^\n]*\n\s*- button "Shopping"/);
    });

    test('quick add: typing, correcting and saving', async ({ app }) => {
        await app.open('/add-expense-wizard');
        await app.tapExact('4', '2', '.', '5', '9', 'Delete the last digit');
        await app.see('$ 42.5');
        await app.tapExact('Next');
        await app.fill('Description', 'Concert snacks');
        await app.press(app.page.getByText('Food', { exact: true }));
        await app.fill('Notes', 'Shared with Sam');
        await app.tapExact('SAVE');
        await app.go('/transactions');
        await app.see(/Concert snacks.*\$42\.50/);
    });

    test('quick add needs an amount', async ({ app }) => {
        await app.open('/add-expense-wizard');
        await app.see('button "Next" [disabled]');
        await app.tapExact('7');
        await app.see('$ 7');
        await expect(app.button('Next')).toBeEnabled();
        await app.tap('Delete the last digit');
        await app.see('button "Next" [disabled]');
    });

    test('quick add: going back keeps the amount', async ({ app }) => {
        await app.open('/add-expense-wizard');
        await app.tapExact('8', '0', 'Next');
        await app.see('Details');
        await app.press(app.page.getByRole('button').first());
        await app.see('Enter Amount', '$ 80');
    });

    test('quick add can be closed', async ({ app }) => {
        await app.open('/dashboard');
        await app.tapExact('Spend');
        await app.see('Enter Amount');
        await app.tapExact('Close');
        await app.see('Safe to spend today');
    });
});
