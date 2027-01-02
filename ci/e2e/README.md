# E2E tests

Playwright tests that use the built web app as a person would: about 200 of
them, in one to two minutes. [E2E_TEST_CASES](../../docs/testing/E2E_TEST_CASES.md)
lists what they cover.

## Running them

```bash
./run_e2e.sh                       # from the repository root
ci\e2e\run_e2e.bat                 # the same on Windows

./run_e2e.sh tests/auth.spec.js    # one file
./run_e2e.sh -g "@flow:budget"     # one flow
./run_e2e.sh --headed              # in a window; or --ui
./run_e2e.sh --repeat-each=5       # is it flaky?
```

Both build the app first, but only when `lib`, `web`, `assets` or the packages
have changed. `--skip-build` uses the build that is there, `--rebuild` makes a
new one in any case. Everything else is passed on to `playwright test`.

| Variable | Meaning |
|---|---|
| `E2E_WORKERS` | How many tests run at a time. By default what processors and memory allow, at most 6 |
| `E2E_WAIT` | How long to wait for something to appear, in milliseconds (15000) |
| `E2E_BROWSER` | Path of a Chromium to use instead of Playwright's own |
| `BUILD_DIR` | The build to test, from the repository root (`build/web`) |

`npx playwright test` in this folder works as well. It reads `.env`, where
`BUILD_DIR` starts from this folder.

## How it works

- The app is built with `E2E_MODE`: it starts signed in as a local user, with the
  same example data every time. No account, server or secret is needed.
- Flutter draws on a canvas. The tests switch on its description for screen
  readers, and read and press that. What they cannot find, a screen reader
  cannot either: give the widget a name instead of working around it.
- `helpers/app.js` has the `app` every test gets: `open`, `go`, `tap`, `fill`,
  `choose`, `see`, `gone`. It fails a test when the app reports an error.
- `helpers/supabase.js` stands in for the server: `signIn(app)` logs in through
  the login page and returns the requests the app sends.

## Why it is fast, and stays reliable

- Each worker keeps its browser window for 25 tests, so the app is rarely
  compiled again. The storage is wiped before each test.
- The app lays out and paints as always, but the browser skips the last step,
  filling in the pixels. The picture after a failure is drawn in full.
- Tests wait for what they need and never for a fixed time. Do not add
  `waitForTimeout`.
- Animations are off, the internet is blocked, and it is always 17 March 2027.
- Nothing is repeated on failure: a test that passes only sometimes is broken.

## Adding a test

```js
const { test } = require('../helpers/app');

test.describe('Accounts @flow:accounts', () => {
    test('a name is required', async ({ app }) => {
        await app.open('/accounts/add_account');
        await app.tapExact('Add Account');
        await app.see(/textbox "Account Name" \[invalid\]/);
    });
});
```

A new `@flow:` tag also goes into `ci/scripts/shared/expectedFlows.js`, which the
report on pull requests uses.

## After a failure

The message shows what was on the screen. `npm run e2e:report` opens the report
with the picture and the console of the app. In CI both are in the `e2e-results`
artifact.
