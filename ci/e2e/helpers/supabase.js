// @ts-check
const { expect } = require('@playwright/test');

/**
 * Stands in for the Supabase server, which the e2e build expects here.
 * See `E2EMode.supabaseUrl`.
 */
const SERVER = 'http://127.0.0.1:54321';

const USER = {
    id: '11111111-1111-4111-8111-111111111111',
    aud: 'authenticated',
    role: 'authenticated',
    email: 'e2e@example.com',
    app_metadata: {},
    user_metadata: {},
    created_at: '2026-01-01T00:00:00Z',
};

const CORS = {
    'access-control-allow-origin': '*',
    'access-control-allow-headers': '*',
    'access-control-allow-methods': '*',
};

function session() {
    const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
    const expires = Math.floor(Date.UTC(2027, 2, 18) / 1000);
    return {
        access_token: [
            encode({ alg: 'HS256', typ: 'JWT' }),
            encode({ sub: USER.id, role: 'authenticated', exp: expires }),
            Buffer.from('test').toString('base64url'),
        ].join('.'),
        token_type: 'bearer',
        refresh_token: 'test',
        expires_in: 50_000,
        expires_at: expires,
        user: USER,
    };
}

/**
 * Answers the app's requests from here on, and returns them as they come in.
 *
 * @param {import('@playwright/test').Page} page
 * @param {Record<string, {status: number, json: unknown}>} answers by the end of the path
 */
async function startSupabase(page, answers = {}) {
    /** @type {{method: string, path: string, query: string, body: any}[]} */
    const requests = [];
    await page.route(`${SERVER}/**`, async (route) => {
        const request = route.request();
        if (request.method() === 'OPTIONS') {
            return route.fulfill({ status: 204, headers: CORS });
        }
        const { pathname, search } = new URL(request.url());
        let body = request.postData();
        try {
            body = JSON.parse(body || 'null');
        } catch (_) {
            // Not JSON, kept as text.
        }
        requests.push({ method: request.method(), path: pathname, query: search, body });
        const own = Object.entries(answers).find(([end]) => pathname.endsWith(end));
        if (own) return route.fulfill({ ...own[1], headers: CORS });
        const json = /\/(token|verify|signup)$/.test(pathname)
            ? session()
            : pathname.endsWith('/user')
              ? USER
              : pathname.startsWith('/auth/')
                ? {}
                : [];
        return route.fulfill({ status: 200, headers: CORS, json });
    });
    return requests;
}

/** Logs the example user out, which also erases the example data. */
async function logOut(app) {
    await app.open('/settings');
    await app.press(app.button('Logout').last());
    await app.tap('Log out and erase');
    await app.see('Explore Demo Mode');
}

/**
 * Signs in through the login page, and waits until the app has asked for the
 * user's data. Returns the requests, like [startSupabase].
 */
async function signIn(app, answers = {}) {
    const requests = await startSupabase(app.page, answers);
    expectNoPush(app);
    await logOut(app);
    await app.tap('Sign Up / Log In');
    await app.see('Welcome back');
    await app.fill(app.page.getByRole('textbox').nth(0), USER.email);
    await app.fill(app.page.getByRole('textbox').nth(1), 'right words');
    await app.tapExact('Sign in');
    await expect.poll(() => requests.some((r) => r.path.endsWith('/profiles'))).toBe(true);
    // The E2E build leaves the login page to the test.
    await app.go('/setup');
    await app.tap('Skip for Now');
    await app.see('Good morning');
    return requests;
}

/** The web app has no Firebase, so it cannot register for notifications. */
function expectNoPush(app) {
    app.expectErrors(/Error syncing device token/);
}

module.exports = { startSupabase, signIn, logOut, expectNoPush, USER };
