import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright';

const url = process.env.DRIVE3D_WEB_URL || 'http://127.0.0.1:8765/';
const origin = new URL(url).origin;
const marker = process.env.DRIVE3D_WEB_READY_MARKER || 'DRIVE3D_READY';
const prefix = process.env.DRIVE3D_WEB_EVIDENCE_PREFIX || 'web';
const errors = [];
const browser = await chromium.launch({
    headless: true,
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--enable-webgl'],
});
try {
    const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
    await page.route('**/*', async route => {
        const target = new URL(route.request().url());
        if (['http:', 'https:'].includes(target.protocol) && target.origin !== origin) {
            errors.push('External request: ' + target.href);
            await route.abort();
        } else await route.continue();
    });
    page.on('pageerror', error => errors.push(String(error)));
    page.on('console', message => {
        const line = message.text();
        console.log('BROWSER', message.type(), line);
        if (message.type() === 'error' || /^(SCRIPT ERROR:|ERROR:|Parse Error:)/m.test(line)) errors.push(line);
    });
    page.on('requestfailed', req => errors.push(req.url() + ': ' + req.failure()?.errorText));
    page.on('response', res => {
        if (res.status() >= 400) errors.push(res.status() + ' ' + res.url());
    });
    await mkdir('build/evidence', { recursive: true });
    for (const restart of [false, true]) {
        const ready = page.waitForEvent('console', {
            predicate: m => m.text().trim() === marker,
            timeout: 90000,
        });
        const navigation = restart ? page.reload({ timeout: 90000 }) : page.goto(url, { timeout: 90000 });
        await Promise.all([ready, navigation]);
        const state = await page.evaluate(() => {
            const canvas = document.querySelector('canvas');
            return { visible: !!canvas && canvas.getBoundingClientRect().width > 100
                && canvas.getBoundingClientRect().height > 100
                && getComputedStyle(canvas).visibility !== 'hidden'
                && getComputedStyle(canvas).display !== 'none',
                webgl2: !!canvas?.getContext('webgl2'),
                isolated: crossOriginIsolated };
        });
        assert.ok(state.visible && state.webgl2, JSON.stringify(state));
        assert.equal(state.isolated, false, 'Non-threaded Web must boot without isolation headers');
        await page.screenshot({ path: 'build/evidence/' + prefix + '-' + (restart ? 'restart' : 'startup') + '.png' });
    }
    for (const viewport of [{ width: 390, height: 844 }, { width: 844, height: 390 }]) {
        await page.setViewportSize(viewport);
        await page.waitForFunction(() => {
            const r = document.querySelector('canvas')?.getBoundingClientRect();
            return r && r.width > 100 && r.height > 100 && r.left >= -1 && r.top >= -1
                && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1;
        });
        await page.screenshot({ path: 'build/evidence/' + prefix + '-' + viewport.width + '.png' });
    }
    assert.deepEqual(errors, []);
    console.log('DRIVE3D_WEB_SMOKE_OK');
} finally {
    await browser.close();
}
