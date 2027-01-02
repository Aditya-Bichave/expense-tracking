// @ts-check
const { test, expect } = require('../helpers/app');
const { signIn } = require('../helpers/supabase');

/** Turning a password into a key is slow on purpose. */
const SLOW = { timeout: 20_000 };

test.describe('Settings @flow:settings', () => {
    test('every section is there', async ({ app }) => {
        await app.open('/settings');
        await app.see('Account', 'Appearance', 'Security', 'Data Management', 'Help & Feedback', 'Legal', 'About');
    });

    for (const mode of ['Stitch', 'Aether', 'Quantum', 'Elemental']) {
        test(`the ${mode} look, and back`, async ({ app }) => {
            await app.open('/settings');
            await app.choose('Select UI Mode', mode);
            await app.see(`UI Mode ${mode}`);
            await app.go('/dashboard');
            await app.see('Grocery Run');
            await app.go('/settings');
            await app.choose('Select UI Mode', 'Liquid Glass');
            await app.see('UI Mode Liquid Glass', 'Hyperlime');
        });
    }

    for (const mode of ['Light', 'Dark']) {
        test(`${mode.toLowerCase()} colours`, async ({ app }) => {
            await app.open('/settings');
            await app.choose('Select Brightness Mode', mode);
            await app.see(`Brightness Mode ${mode}`);
        });
    }

    test('every palette', async ({ app }) => {
        await app.open('/settings');
        for (const palette of ['Electric', 'Hyperlime', 'Coral Pop', 'Ultraviolet', 'Mint', 'Mango', 'Pulse']) {
            await app.tapExact(palette);
        }
        await app.see('Appearance');
    });

    const lock = (app) => app.page.getByRole('switch').last();

    test('app lock: a PIN has four digits', async ({ app }) => {
        await app.open('/settings');
        await app.press(lock(app));
        await app.fill('Enter 4-digit PIN', '12');
        await app.tapExact('Save');
        await app.see('Set PIN');
        await app.tapExact('Cancel');
        await app.see('Appearance');
        await expect(lock(app)).not.toBeChecked();
    });

    test('app lock: on, another PIN, and off', async ({ app }) => {
        await app.open('/settings');
        await app.press(lock(app));
        await app.fill('Enter 4-digit PIN', '1234');
        await app.tapExact('Save');
        await expect(lock(app)).toBeChecked();
        await app.tap('Change PIN');
        await app.fill('Enter 4-digit PIN', '4321');
        await app.tapExact('Save');
        await app.see('Appearance');
        await app.press(lock(app));
        await expect(lock(app)).not.toBeChecked();
        await app.gone('Change PIN');
    });

    test('a backup asks for a password and is saved', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Backup Data');
        await app.see('Backup Password');
        await app.fill(app.page.getByRole('textbox').first(), 'long enough words');
        const download = app.page.waitForEvent('download', SLOW);
        await app.tapExact('OK');
        expect((await download).suggestedFilename()).toMatch(/backup/i);
    });

    test('a backup can be cancelled', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Backup Data');
        await app.tapExact('Cancel');
        await app.see('Data Management');
    });

    test('clearing all data, after thinking twice', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Clear All Data');
        await app.see('This cannot be undone.');
        await app.tapExact('Cancel');
        await app.see('Data Management');
        await app.go('/transactions');
        await app.see('Grocery Run');
        await app.go('/settings');
        await app.tap('Clear All Data');
        await app.tapExact('Clear Data');
        await app.see('All data cleared successfully!', 'Data Management');
        await app.go('/transactions');
        await app.see('No transactions recorded yet');
    });

    test('restoring asks first, then for the password', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Restore Data');
        await app.see('will overwrite all current data');
        await app.tapExact('Restore');
        await app.see('Backup Password');
        await app.tapExact('Cancel');
        await app.see('Data Management');
    });

    test('a backup brings everything back after clearing', async ({ app }, testInfo) => {
        const file = testInfo.outputPath('backup.json');
        const password = async () => {
            await app.see('Backup Password');
            await app.fill(app.page.getByRole('textbox').last(), 'long enough words');
            await app.tapExact('OK');
        };
        await app.open('/settings');
        const download = app.page.waitForEvent('download', SLOW);
        await app.tap('Backup Data');
        await password();
        await (await download).saveAs(file);

        await app.tap('Clear All Data');
        await app.tapExact('Clear Data');
        await app.see('All data cleared successfully!');

        const chooser = app.page.waitForEvent('filechooser', SLOW);
        await app.tap('Restore Data');
        await app.tapExact('Restore');
        await password();
        await (await chooser).setFiles(file);
        await app.page.getByText('Restore successful!').first().waitFor(SLOW);
        await app.go('/accounts');
        await app.see('Total Assets: $10,713.51', 'Main Checking Bank $5,348.01');
    });

    test('cloud backup saves a copy', async ({ app }) => {
        const requests = await signIn(app, {
            '/save_backup': {
                status: 200,
                json: [{ id: 'b1', created_at: '2027-03-17T10:12:00Z', records: 0 }],
            },
        });
        await app.go('/settings');
        await app.see('are only on this device');
        await app.press(app.page.getByRole('switch').first());
        await app.see('Back up now');
        await app.gone('Could not reach the server');
        expect(requests.filter((r) => r.path.endsWith('/save_backup')).length).toBeGreaterThan(0);
    });

    test('cloud backup without a server says so', async ({ app }) => {
        await signIn(app, { '/save_backup': { status: 500, json: { message: 'down' } } });
        await app.go('/settings');
        await app.press(app.page.getByRole('switch').first());
        await app.see('Could not reach the server', 'Back up now');
    });

    test('changing the password', async ({ app }) => {
        const requests = await signIn(app);
        await app.go('/settings');
        await app.tap('Set a new password');
        await app.fill('New password', 'quite a long one');
        await app.tapExact('Save');
        await expect
            .poll(() => requests.find((r) => r.method === 'PUT' && r.path.endsWith('/user'))?.body)
            .toMatchObject({ password: 'quite a long one' });
    });

    test('deleting the account, after typing it out', async ({ app }) => {
        const requests = await signIn(app);
        await app.go('/settings');
        await app.tap('Delete account');
        await app.tap('Keep my account');
        await app.see('Data Management');
        await app.tap('Delete account');
        await expect(app.button('Delete account').last()).toBeDisabled();
        await app.fill(app.page.getByRole('textbox').last(), 'DELETE');
        await app.press(app.button('Delete account').last());
        await app.see('Sign in Sync your groups');
        expect(requests.filter((r) => r.path.endsWith('/delete-account'))).toHaveLength(1);
    });

    for (const name of ['Help Center', 'Privacy Policy', 'Terms of Service']) {
        test(`${name} opens a new window`, async ({ app }) => {
            await app.open('/settings');
            const popup = app.page.waitForEvent('popup');
            await app.tap(name);
            await (await popup).close();
            await app.see('Data Management');
        });
    }

    test('the trash: empty at first', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Trash Bin');
        await app.see('Nothing in the trash');
    });

    test('about the app', async ({ app }) => {
        await app.open('/settings');
        await app.tap('About App');
        await app.see('Financial OS', 'Version 1.0.0');
    });

    test('the licences', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Open Source Licenses');
        await app.see('Licenses', 'Powered by Flutter');
    });

    test('the plan leads to what Pro adds', async ({ app }) => {
        await app.open('/settings');
        await app.tap('Free plan');
        await app.see('Tracking is free, always.');
    });
});
