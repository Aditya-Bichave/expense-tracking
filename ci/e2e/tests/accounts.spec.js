// @ts-check
const { test, expect } = require('../helpers/app');

test.describe('Accounts @flow:accounts', () => {
    const add = async (app, name) => {
        await app.open('/accounts/add_account');
        await app.fill('Account Name', name);
        await app.fill('Initial Balance', '250');
        await app.tapExact('Add Account');
        await app.see('Account added successfully');
        await app.go('/accounts');
        await app.see(name);
    };

    test('the list with its total', async ({ app }) => {
        await app.open('/accounts');
        await app.see(
            'Total Assets: $10,713.51',
            'Rainy Day Fund Bank $5,300.00',
            'Cash Wallet Cash $65.50',
            'Main Checking Bank $5,348.01',
        );
    });

    test('adding one raises the total', async ({ app }) => {
        await add(app, 'Holiday jar');
        await app.see('Holiday jar Bank $250.00', 'Total Assets: $10,963.51');
    });

    test('a name is required', async ({ app }) => {
        await app.open('/accounts/add_account');
        await app.tapExact('Add Account');
        await app.see(/textbox "Account Name" \[invalid\]/);
        await app.at('/accounts/add_account');
    });

    test('adding one of another type', async ({ app }) => {
        await app.open('/accounts/add_account');
        await app.fill('Account Name', 'Card');
        await app.choose('Account Type', 'Cash');
        await app.see('Account Type Cash');
        await app.tapExact('Add Account');
        await app.see('Card Cash $0.00');
    });

    test('an account opens with what was saved', async ({ app }) => {
        await app.open('/accounts');
        await app.tap(/^Cash Wallet/);
        await app.see('Edit Account', 'Account Type Cash');
        const name = app.field('Account Name');
        await name.focus();
        await expect(name).toHaveValue('Cash Wallet');
    });

    test('correcting the balance', async ({ app }) => {
        await app.open('/accounts');
        await app.tap(/^Cash Wallet/);
        await app.fill('Current Balance', '100');
        await app.tap('Update Account');
        await app.see('Cash Wallet Cash $100.00', 'Total Assets: $10,748.01');
    });

    test('renaming one', async ({ app }) => {
        await app.open('/accounts');
        await app.tap(/^Cash Wallet/);
        await app.fill('Account Name', 'Purse');
        await app.tap('Update Account');
        await app.see('Purse Cash $65.50');
        await app.gone('Cash Wallet');
    });

    test('deleting one that is not used', async ({ app }) => {
        await add(app, 'Holiday jar');
        await app.tap(/^Holiday jar/);
        await app.tap('Delete Account');
        await app.tapExact('Delete');
        await app.see('Total Assets: $10,713.51');
        await app.gone('Holiday jar');
    });

    test('one that is used stays and says why', async ({ app }) => {
        await app.open('/accounts');
        await app.tap(/^Main Checking/);
        await app.tap('Delete Account');
        await app.tapExact('Delete');
        await app.see('recurring transaction uses');
        await app.tapExact('Back');
        await app.see('Main Checking Bank $5,348.01');
    });

    test('cancelling the deletion keeps it', async ({ app }) => {
        await app.open('/accounts');
        await app.tap(/^Cash Wallet/);
        await app.tap('Delete Account');
        await app.tapExact('Cancel');
        await app.tapExact('Back');
        await app.see('Cash Wallet Cash $65.50');
    });

    test('a new one can be chosen for an expense', async ({ app }) => {
        await add(app, 'Holiday jar');
        await app.go('/transactions/add');
        await app.choose('Select Account', 'Holiday jar');
        await app.see('Account * Holiday jar');
        await expect(app.button('Add Transaction', { exact: true }).first()).toBeEnabled();
    });
});
