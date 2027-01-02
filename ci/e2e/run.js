// @ts-check
// Builds the app when it changed, then runs the E2E tests. Used through
// run_e2e.sh and run_e2e.bat, so that both do the same.
const { spawnSync } = require('child_process');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const E2E_DIR = __dirname;
const ROOT = path.resolve(E2E_DIR, '../..');
const BUILD_DIR = path.resolve(ROOT, process.env.BUILD_DIR || 'build/web');
const STAMP = path.join(BUILD_DIR, '.e2e-build');

const BUILD = [
    'build',
    'web',
    '--release',
    '--pwa-strategy=none',
    // The tests have no internet: the drawing engine comes with the app.
    '--no-web-resources-cdn',
    '--no-wasm-dry-run',
    '--dart-define=E2E_MODE=true',
];
/** What the web build is made of. Keep in step with the cache in flutter-ci.yml. */
const SOURCES = [
    'lib',
    'web',
    'assets',
    'pubspec.yaml',
    'pubspec.lock',
    '.github/actions/setup-flutter/action.yml',
];

const OWN = ['--build-only', '--rebuild', '--skip-build', '--skip-deps'];
const args = process.argv.slice(2);
const has = (/** @type {string} */ flag) => args.includes(flag);

function run(/** @type {string} */ command, /** @type {string[]} */ rest, cwd = ROOT, env = {}) {
    // Windows starts flutter.bat and npx.cmd only through a shell.
    const shell = process.platform === 'win32';
    const quoted = shell ? rest.map((a) => (/[\s|()<>&^]/.test(a) ? `"${a}"` : a)) : rest;
    const { status, error } = spawnSync(command, quoted, {
        cwd,
        shell,
        stdio: 'inherit',
        env: { ...process.env, ...env },
    });
    if (error) console.error(`[ERROR] ${command}: ${error.message}`);
    return status ?? 1;
}

function must(/** @type {string} */ what, /** @type {number} */ status) {
    if (status === 0) return;
    console.error(`[ERROR] ${what} failed`);
    process.exit(status);
}

function files(/** @type {string} */ at) {
    const full = path.join(ROOT, at);
    if (!fs.existsSync(full)) return [];
    if (fs.statSync(full).isFile()) return [at];
    return fs
        .readdirSync(full, { recursive: true, withFileTypes: true })
        .filter((entry) => entry.isFile())
        .map((entry) => path.relative(ROOT, path.join(entry.parentPath ?? entry.path, entry.name)))
        .sort();
}

/** Changes when the app, the flags or the build itself does. */
function fingerprint() {
    const hash = crypto.createHash('sha256').update(BUILD.join(' '));
    for (const file of SOURCES.flatMap(files)) {
        hash.update(`\n${file}\n`).update(fs.readFileSync(path.join(ROOT, file)));
    }
    // Another `flutter build web` leaves the stamp, but not the same app.
    const app = path.join(BUILD_DIR, 'main.dart.js');
    if (fs.existsSync(app)) hash.update(fs.readFileSync(app));
    return hash.digest('hex');
}

function build() {
    if (has('--skip-build')) {
        if (fs.existsSync(path.join(BUILD_DIR, 'index.html'))) return;
        console.error(`[ERROR] No build in ${BUILD_DIR}. Run without --skip-build first.`);
        process.exit(1);
    }
    const last = fs.existsSync(STAMP) ? fs.readFileSync(STAMP, 'utf8') : '';
    if (!has('--rebuild') && last === fingerprint()) {
        console.log('[SKIP] The app has not changed since the last build.');
        return;
    }
    console.log('[BUILD] Building the web app in E2E mode...');
    must('Flutter web build', run('flutter', [...BUILD, '-o', BUILD_DIR]));
    fs.writeFileSync(STAMP, fingerprint());
}

function prepare() {
    if (!fs.existsSync(path.join(E2E_DIR, 'node_modules'))) {
        must('npm ci', run('npm', ['ci'], E2E_DIR));
    }
    // CI installs the browser itself. `--with-deps` runs apt-get, which can
    // hang for minutes there, so it is only for a first run on a Linux desktop.
    if (has('--skip-deps') || process.env.E2E_SKIP_DEPS === '1' || process.env.E2E_BROWSER) return;
    const { chromium } = require('@playwright/test');
    if (fs.existsSync(chromium.executablePath())) return;
    const extra = process.platform === 'linux' ? ['--with-deps'] : [];
    must('Browser install', run('npx', ['playwright', 'install', 'chromium', ...extra], E2E_DIR));
}

build();
if (has('--build-only')) process.exit(0);
prepare();
// Playwright wants slashes in the path of a file, also on Windows.
const rest = args
    .filter((arg) => !OWN.includes(arg))
    .map((arg) => (/^[^ ]+\.spec\.js(:\d+)?$/.test(arg) ? arg.replace(/\\/g, '/') : arg));
process.exit(run('npx', ['playwright', 'test', ...rest], E2E_DIR, { BUILD_DIR }));
