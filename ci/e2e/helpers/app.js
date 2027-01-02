// @ts-check
const { test: base, expect } = require('@playwright/test');

/**
 * Every test sees this moment as "now", whatever day it runs on. The example
 * data is dated relative to today, so without it the figures of a month would
 * change from day to day, and be empty at the start of one.
 */
const NOW = Date.UTC(2027, 2, 17, 10, 12); // Wednesday, 17 March 2027

const PORT = Number(process.env.E2E_PORT || 8080);
const ORIGIN = (process.env.APP_BASE_URL || `http://localhost:${PORT}`).replace(/\/$/, '');

/** How long to wait for something to appear. Only a failing test takes this long. */
const WAIT = Number(process.env.E2E_WAIT || 15_000);

const PHONE = { width: 430, height: 2000 }; // tall, so forms fit without scrolling

/** What a browser reports although nothing is wrong with the app. */
const HARMLESS = [
    'ERR_NAME_NOT_RESOLVED',
    'ERR_CONNECTION_REFUSED',
    'back/forward cache',
];

/** Runs in the page before the app starts. */
function prepare(now) {
    const Real = Date;
    const offset = now - Real.now();
    // @ts-ignore
    window.Date = class extends Real {
        constructor(...args) {
            // @ts-ignore
            if (args.length) super(...args);
            else super(Real.now() + offset);
        }
        static now() {
            return Real.now() + offset;
        }
    };
    // Notes which fields Flutter listens to, see `attached`.
    const { addEventListener, removeEventListener } = EventTarget.prototype;
    EventTarget.prototype.addEventListener = function (type, ...rest) {
        if (type === 'input') this['heard'] = true;
        return addEventListener.call(this, type, ...rest);
    };
    EventTarget.prototype.removeEventListener = function (type, ...rest) {
        if (type === 'input') this['heard'] = false;
        return removeEventListener.call(this, type, ...rest);
    };
    // A browser without a graphics card spends most of its time here, and the
    // tests read the description below, not the pixels. The app does not notice.
    for (const Context of [WebGLRenderingContext, WebGL2RenderingContext]) {
        const gl = Context.prototype;
        for (const name of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced']) {
            const draw = gl[name];
            gl[name] = function (...args) {
                if (window['E2E_DRAW']) draw.apply(this, args);
            };
        }
    }
    // Flutter draws on a canvas. The button it offers to screen readers makes it
    // describe the screen in HTML as well, which is what the tests read and press.
    const timer = setInterval(() => {
        const button = document.querySelector('flt-semantics-placeholder');
        if (!button) return;
        clearInterval(timer);
        // @ts-ignore
        button.click();
    }, 5);
}

/**
 * Runs in the page: puts the cursor into a field and waits until Flutter
 * listens to it, which takes a few frames. What is typed before that is lost.
 * Says whether that worked: a page that is still sliding in may replace the
 * field, or take the cursor away again.
 */
async function attached(field) {
    const nextFrame = () => new Promise(requestAnimationFrame);
    for (let frame = 1; field.isConnected; frame++) {
        // Flutter misses it when the page itself puts the cursor here early.
        if (frame % 15 === 0) field.blur();
        if (document.activeElement !== field) field.focus();
        else if (field.heard) break;
        await nextFrame();
    }
    await nextFrame();
    return document.activeElement === field && field.heard === true;
}

class App {
    /**
     * @param {import('@playwright/test').Page} page
     * @param {import('@playwright/test').CDPSession} cdp
     */
    constructor(page, cdp) {
        this.page = page;
        this.cdp = cdp;
        /** @type {string[]} */
        this.errors = [];
        /** @type {string[]} */
        this.log = [];
        /** @type {RegExp[]} */
        this.expected = [];
    }

    /** Starts the app afresh at [route], with the example data and no more. */
    async open(route = '/dashboard') {
        await this.page.goto('about:blank');
        await this.cdp.send('Storage.clearDataForOrigin', {
            origin: ORIGIN,
            storageTypes: 'indexeddb,local_storage,cookies',
        });
        await this.page.goto(`${ORIGIN}/#${route}`, { waitUntil: 'commit' });
        await this.page.waitForFunction(
            () => window['E2E_FLUTTER_READY'] === true && document.querySelectorAll('flt-semantics').length > 3,
            undefined,
            { timeout: 30_000 },
        );
    }

    /** Goes to [route] inside the running app, as a link would. */
    async go(route) {
        await this.page.evaluate((hash) => {
            window.location.hash = hash;
        }, route);
    }

    button(name, options = {}) {
        return this.page.getByRole('button', { name, ...options });
    }

    field(name) {
        return this.page.getByRole('textbox', { name });
    }

    heading(name) {
        return this.page.getByRole('heading', { name });
    }

    /** Presses buttons one after another. Strings match a part of the name. */
    async tap(...names) {
        for (const name of names) await this.press(this.button(name).first());
    }

    /** Presses the button that is called exactly [name]. */
    async tapExact(...names) {
        for (const name of names) await this.press(this.button(name, { exact: true }).first());
    }

    /**
     * Waits until the screen has stopped moving: while a page slides in, the
     * app ignores what is pressed. Gives up when something moves all the time.
     */
    async settle() {
        await this.page.evaluate(async () => {
            let still = 0;
            const observer = new MutationObserver(() => {
                still = 0;
            });
            observer.observe(document.body, { subtree: true, childList: true, attributes: true, characterData: true });
            for (let frame = 0; still < 3 && frame < 90; frame++) {
                await new Promise(requestAnimationFrame);
                still++;
            }
            observer.disconnect();
        });
    }

    /**
     * Presses [target] once it can be, the way a screen reader does. A click
     * with the mouse reaches Flutter on two ways, and on a slow computer it
     * then counts twice.
     */
    async press(target) {
        await expect(target).toBeVisible({ timeout: WAIT });
        await expect(target).toBeEnabled({ timeout: WAIT });
        await this.settle();
        await target.dispatchEvent('click');
        await this.settle();
    }

    /** Types into the field called [name], or into a given one. */
    async fill(name, text) {
        const known = typeof name === 'string' || name instanceof RegExp;
        const field = known ? this.field(name).first() : name;
        await this.settle();
        await expect(async () => {
            expect(await field.evaluate(attached, undefined, { timeout: WAIT })).toBe(true);
            await field.fill(text);
            await this.settle();
        }).toPass({ intervals: [20], timeout: WAIT });
    }

    /** Pushes the row called [name] to the left, which offers to delete it. */
    async swipe(name) {
        const row = this.button(name).or(this.page.getByRole('group', { name })).first();
        const box = await row.boundingBox();
        if (!box) throw new Error(`Nothing to swipe: ${name}`);
        // Left of the middle and near the top, away from the buttons of the row.
        const y = box.y + 18;
        const { mouse } = this.page;
        await mouse.move(box.x + box.width * 0.75, y);
        await mouse.down();
        for (let part = 0.7; part > 0.05; part -= 0.1) {
            await mouse.move(box.x + box.width * part, y);
            await this.settle();
        }
        await mouse.up();
    }

    /** Opens the menu [button] and picks [option]. */
    async choose(button, option) {
        await this.tap(button);
        await this.press(this.page.getByRole('menuitem', { name: option }).first());
    }

    /** Everything on the screen, as a screen reader would get it. */
    async screen() {
        const tree = await this.page.locator('body').ariaSnapshot();
        return tree.replace(/\\"/g, '"');
    }

    /** Waits until all of [texts] are on the screen. */
    async see(...texts) {
        await expect(async () => {
            const screen = await this.screen();
            for (const text of texts) {
                const found = text instanceof RegExp ? text.test(screen) : screen.includes(text);
                if (!found) throw new Error(`Not on the screen: ${text}\n\n${screen}`);
            }
        }).toPass({ intervals: [20, 40, 60, 100, 200], timeout: WAIT });
    }

    /** Waits until none of [texts] is on the screen. Call [see] first. */
    async gone(...texts) {
        await expect(async () => {
            const screen = await this.screen();
            for (const text of texts) {
                const found = text instanceof RegExp ? text.test(screen) : screen.includes(text);
                if (found) throw new Error(`Still on the screen: ${text}\n\n${screen}`);
            }
        }).toPass({ intervals: [20, 40, 60, 100, 200], timeout: WAIT });
    }

    /** Waits until the address ends with [route], or matches it. */
    async at(route) {
        await expect
            .poll(() => new URL(this.page.url()).hash.slice(1), { intervals: [20, 50, 100], timeout: WAIT })
            .toMatch(route instanceof RegExp ? route : new RegExp(`^${route}$`));
    }

    /** For a test that causes errors on purpose. */
    expectErrors(...patterns) {
        this.expected.push(...patterns);
    }
}

/** Draws the screen after all. Another size makes the app paint it again. */
async function picture(page) {
    await page.evaluate(() => {
        window['E2E_DRAW'] = true;
    });
    const size = page.viewportSize();
    await page.setViewportSize({ width: size.width, height: size.height - 1 });
    await page.waitForTimeout(500);
    return page.screenshot();
}

/** A window grows with every start of the app, so it is replaced after these. */
const TESTS_PER_WINDOW = 25;

/** @param {import('@playwright/test').Browser} browser */
async function openWindow(browser) {
    const context = await browser.newContext({
        viewport: PHONE,
        // Most of the work is drawing, and no test looks at the pixels.
        deviceScaleFactor: 0.5,
        locale: 'en-US',
        timezoneId: 'UTC',
        reducedMotion: 'reduce',
        permissions: ['clipboard-read', 'clipboard-write'],
    });
    context.setDefaultTimeout(WAIT);
    await context.addInitScript(prepare, NOW);
    const page = await context.newPage();
    return { context, page, cdp: await context.newCDPSession(page), tests: 0 };
}

/**
 * Each worker keeps its window from test to test: the browser then has the app
 * compiled already. Nothing else is kept, `open` wipes the storage.
 */
const test = base.extend({
    windows: [
        async ({ browser }, use) => {
            let window = await openWindow(browser);
            await use(async () => {
                if (window.tests++ >= TESTS_PER_WINDOW) {
                    await window.context.close();
                    window = await openWindow(browser);
                }
                return window;
            });
            await window.context.close();
        },
        { scope: 'worker' },
    ],

    app: async ({ windows }, use, testInfo) => {
        const { page, cdp } = await windows();
        await page.setViewportSize(PHONE);
        const app = new App(page, cdp);
        const onConsole = (message) => {
            const text = message.text();
            app.log.push(text);
            if (/SEVERE|EXCEPTION CAUGHT/.test(text)) app.errors.push(text.slice(0, 400));
        };
        const onError = (error) => app.errors.push(error.message);
        page.on('console', onConsole);
        page.on('pageerror', onError);

        await use(app);

        page.off('console', onConsole);
        page.off('pageerror', onError);
        await page.unrouteAll({ behavior: 'ignoreErrors' });
        
        const errors = app.errors.filter(
            (error) => !HARMLESS.some((text) => error.includes(text)) && !app.expected.some((e) => e.test(error)),
        );
        if (testInfo.status !== testInfo.expectedStatus || errors.length > 0) {
            await testInfo.attach('screen', { body: await picture(page), contentType: 'image/png' });
            await testInfo.attach('console', { body: app.log.join('\n'), contentType: 'text/plain' });
        }
        expect(errors, 'errors the app reported').toEqual([]);
    },
});

module.exports = { test, expect, App, ORIGIN, PORT, NOW };
