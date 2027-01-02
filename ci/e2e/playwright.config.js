// @ts-check
require('dotenv').config({ path: __dirname + '/.env', quiet: true });

const os = require('os');
const { defineConfig, devices } = require('@playwright/test');
const { PORT, ORIGIN } = require('./helpers/app');

const BUILD_DIR = process.env.BUILD_DIR || '../../build/web';

// More browsers than processors, or than fit in memory, make every one slower.
const workers =
    Number(process.env.E2E_WORKERS) ||
    Math.max(1, Math.min(os.availableParallelism(), Math.floor(os.freemem() / 2 ** 30 / 1.25), 6));

module.exports = defineConfig({
    testDir: './tests',
    fullyParallel: true,
    forbidOnly: !!process.env.CI,
    // A test that passes only when repeated hides a fault.
    retries: 0,
    workers,
    timeout: 60_000,
    expect: { timeout: 15_000 },

    reporter: [
        ['list'],
        ['./helpers/coverageReporter.js', { outputFile: './test-results/e2e-coverage.json' }],
        ['html', { outputFolder: 'playwright-report', open: 'never' }],
    ],

    use: {
        ...devices['Desktop Chrome'],
        launchOptions: {
            executablePath: process.env.E2E_BROWSER || undefined,
            // Nothing but the test server can be reached: results must not
            // depend on someone else's server, and waiting for one takes time.
            args: ['--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE localhost'],
        },
    },

    webServer: {
        command: `node helpers/server.js "${BUILD_DIR}" ${PORT}`,
        url: ORIGIN,
        reuseExistingServer: !process.env.CI,
        timeout: 20_000,
    },

    outputDir: './test-results',
});
