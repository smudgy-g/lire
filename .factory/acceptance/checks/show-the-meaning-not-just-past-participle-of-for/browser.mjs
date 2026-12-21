import { chromium } from '/check-modules/node_modules/playwright-core/index.mjs';
import { readFileSync } from 'node:fs';

const base = process.env.MOCK_APP;
const content = readFileSync('/check/content.js', 'utf8');
const browser = await chromium.launch({ args: ['--disable-dev-shm-usage'] });
const page = await browser.newPage();
page.setDefaultTimeout(15000);
await page.route((url) => url.hostname !== '127.0.0.1', (route) => route.abort());
await page.route(`${base}/ext-test`, (route) =>
	route.fulfill({
		contentType: 'text/html',
		body: '<!doctype html><html lang="fr"><body><p style="display:inline-block;font-size:40px">pu</p></body></html>'
	})
);
await page.addInitScript(() => {
	// Lets the check read the popover, which the extension attaches in a closed shadow root.
	const attach = Element.prototype.attachShadow;
	Element.prototype.attachShadow = function (init) {
		return attach.call(this, { ...init, mode: 'open' });
	};
	// Stands in for the extension's background script, which fetches the app's API.
	window.chrome = {
		runtime: {
			sendMessage: async ({ word, lang }) => {
				const query = new URLSearchParams({ lang, word, form: word });
				const response = await fetch(`/api/define?${query}`);
				const { gloss } = await response.json();
				return { gloss };
			}
		}
	};
});
let status = 1;
try {
	await page.goto(`${base}/ext-test`);
	await page.addScriptTag({ content });
	await page.getByText('pu', { exact: true }).click();
	const dialog = page.getByRole('dialog');
	await dialog.getByText('can, to be able to').waitFor();
	const text = await dialog.innerText();
	console.log(`popover: ${JSON.stringify(text)}`);
	if (!text.includes('past participle of pouvoir')) throw new Error('no form description in the popover');
	console.log('ok   extension popover shows description and meaning');
	status = 0;
} catch (error) {
	console.log(`FAIL extension popover: ${error.message}`);
	try {
		console.log(`       saw: ${JSON.stringify(await page.getByRole('dialog').innerText())}`);
	} catch {}
}
await browser.close();
process.exit(status);
