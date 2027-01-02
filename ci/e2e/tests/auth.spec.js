// @ts-check
const { test, expect } = require('../helpers/app');
const { startSupabase, logOut, expectNoPush } = require('../helpers/supabase');

test.describe('Starting, signing in and out @flow:auth', () => {
    const openLogin = async (app) => {
        await logOut(app);
        await app.tap('Sign Up / Log In');
        await app.see('Welcome back');
    };
    // These fields have no name a screen reader could read out.
    const first = (app) => app.page.getByRole('textbox').first();
    const password = (app) => app.page.getByRole('textbox').nth(1);

    test('a signed-in user lands on the dashboard', async ({ app }) => {
        await app.open('/dashboard');
        await app.see('Good morning, E2E');
        await app.at('/dashboard');
    });

    for (const route of ['/login', '/setup', '/verify-otp', '/profile-setup', '/lock']) {
        test(`a signed-in user is kept out of ${route}`, async ({ app }) => {
            await app.open(route);
            await app.see('Safe to spend today');
        });
    }

    test('logging out asks first, and cancelling keeps everything', async ({ app }) => {
        await app.open('/settings');
        await app.press(app.button('Logout').last());
        await app.see('This erases your transactions');
        await app.tap('Cancel');
        await app.see('Appearance');
        await app.go('/transactions');
        await app.see('Grocery Run');
    });

    test('logging out erases the data and shows the setup', async ({ app }) => {
        await logOut(app);
        await app.at('/setup');
        await app.tap('Skip for Now');
        await app.see('No plan yet', 'Balance $0.00');
        await app.gone('Grocery Run');
        await app.gone('Hawaii Trip Fund');
    });

    test('after logging out, a link to a page inside leads to the setup', async ({ app }) => {
        await logOut(app);
        await app.go('/transactions');
        await app.see('Skip for Now');
        await app.gone('Grocery Run');
    });

    test('demo mode shows example data and can be left', async ({ app }) => {
        await logOut(app);
        await app.tap('Explore Demo Mode');
        await app.see('Grocery Run', 'Demo Mode Active');
        await app.tap('Exit Demo');
        await app.see('Exit Demo Mode?');
        await app.tapExact('Exit');
        await app.see('Explore Demo Mode');
    });

    test('the currency chosen in the setup is used', async ({ app }) => {
        await logOut(app);
        await app.tap('Currency: United States');
        await app.press(app.page.getByRole('radio', { name: 'India' }));
        await app.see('Currency: India');
        await app.tap('Skip for Now');
        await app.see('₹0.00');
    });

    test('the login checks the email address', async ({ app }) => {
        await openLogin(app);
        await app.fill(first(app), 'nobody');
        await app.fill(password(app), 'long enough');
        await app.tapExact('Sign in');
        await app.see('Please enter a valid email address');
    });

    test('the login asks for the password', async ({ app }) => {
        await openLogin(app);
        await app.fill(first(app), 'e2e@example.com');
        await app.tapExact('Sign in');
        await app.see('Please enter your password');
    });

    test('the password can be shown', async ({ app }) => {
        await openLogin(app);
        await app.fill(password(app), 'secret words');
        await expect(password(app)).toHaveAttribute('type', 'password');
        await app.tap('Show password');
        await app.see('Hide password');
        await expect(password(app)).not.toHaveAttribute('type', 'password');
    });

    test('a wrong password is reported', async ({ app }) => {
        await startSupabase(app.page, {
            '/token': { status: 400, json: { code: 400, error_code: 'invalid_credentials', msg: 'Invalid login credentials' } },
        });
        await openLogin(app);
        await app.fill(first(app), 'e2e@example.com');
        await app.fill(password(app), 'wrong words');
        await app.tapExact('Sign in');
        await app.see('That email and password don’t match.');
        await app.at('/login');
    });

    test('signing in sends the address and the password', async ({ app }) => {
        expectNoPush(app);
        const requests = await startSupabase(app.page);
        await openLogin(app);
        await app.fill(first(app), 'e2e@example.com');
        await app.fill(password(app), 'right words');
        await app.tapExact('Sign in');
        await expect.poll(() => requests.find((r) => r.path.endsWith('/token'))?.body).toMatchObject({
            email: 'e2e@example.com',
            password: 'right words',
        });
    });

    test('creating an account', async ({ app }) => {
        expectNoPush(app);
        const requests = await startSupabase(app.page);
        await openLogin(app);
        await app.tap('Create an account');
        await app.see('Start saving');
        await app.fill(first(app), 'new@example.com');
        await app.fill(password(app), 'short');
        await app.tapExact('Create account');
        await app.see(/Use at least \d+ characters/);
        await app.fill(password(app), 'long enough words');
        await app.tapExact('Create account');
        await expect.poll(() => requests.find((r) => r.path.endsWith('/signup'))?.body?.email).toBe('new@example.com');
    });

    test('a magic link is sent', async ({ app }) => {
        expectNoPush(app);
        const requests = await startSupabase(app.page);
        await openLogin(app);
        await app.fill(first(app), 'e2e@example.com');
        await app.tap('Send Magic Link');
        await app.see('Magic link sent to e2e@example.com');
        expect(requests.find((r) => r.path.endsWith('/otp'))?.body.email).toBe('e2e@example.com');
    });

    test('a forgotten password', async ({ app }) => {
        expectNoPush(app);
        const requests = await startSupabase(app.page);
        await openLogin(app);
        await app.fill(first(app), 'e2e@example.com');
        await app.tap('Forgot password?');
        await app.see('a reset link is on its way');
        expect(requests.some((r) => r.path.endsWith('/recover'))).toBe(true);
    });

    test('a phone number needs its country code', async ({ app }) => {
        await openLogin(app);
        await app.tapExact('Phone');
        await app.fill(first(app), '12');
        await app.tap('Send OTP');
        await app.see('Please enter a valid phone number');
    });

    test('a wrong code from the phone, then the right one', async ({ app }) => {
        const answers = { '/verify': { status: 403, json: { code: 403, error_code: 'otp_expired', msg: 'Token has expired or is invalid' } } };
        expectNoPush(app);
        const requests = await startSupabase(app.page, answers);
        await openLogin(app);
        await app.tapExact('Phone');
        await app.fill(first(app), '+919876543210');
        await app.tap('Send OTP');
        await app.see('Enter OTP sent to');
        await app.tapExact('Verify');
        await app.see('Please enter the OTP');
        await app.fill(first(app), '000000');
        await app.tapExact('Verify');
        await app.see('That code is wrong or has expired.');
        // @ts-ignore
        delete answers['/verify'];
        await app.fill(first(app), '123456');
        await app.tapExact('Verify');
        await expect.poll(() => requests.filter((r) => r.path.endsWith('/verify')).at(-1)?.body?.token).toBe('123456');
        // Only once signed in does the app ask for the profile.
        await expect.poll(() => requests.some((r) => r.path.endsWith('/profiles'))).toBe(true);
    });

    test('a new password must be long enough', async ({ app }) => {
        await app.open('/new-password');
        await app.fill('New password', 'short');
        await app.tapExact('Save');
        await app.see(/Use at least \d+ characters/);
    });
});
