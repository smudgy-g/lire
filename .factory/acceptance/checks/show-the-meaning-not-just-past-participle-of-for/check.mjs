import { readFileSync } from 'node:fs';
const base = process.env.MOCK_APP;
const log = process.env.MOCK_LOG;
const failures = [];
const note = (ok, what, saw) => {
	console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
	if (!ok) {
		console.log(`       saw: ${saw}`);
		failures.push(what);
	}
};
const requests = () => readFileSync(log, 'utf8').split('\n').filter(Boolean);

async function define(lang, word) {
	const before = requests().length;
	const response = await fetch(`${base}/api/define?lang=${lang}&word=${encodeURIComponent(word)}&form=${encodeURIComponent(word)}`);
	const body = await response.json().catch(() => ({}));
	return {
		status: response.status,
		gloss: body.gloss ?? null,
		cache: response.headers.get('cache-control') || '',
		requests: requests().slice(before)
	};
}
const cached = (r) => /s-maxage/.test(r.cache);

let r = await define('fr', 'pu');
note(r.gloss?.includes('past participle of pouvoir') && r.gloss.includes('can, to be able to'), 'pu: form description and meaning of pouvoir', JSON.stringify(r));
note(r.requests.length === 2, 'pu: exactly one extra request', JSON.stringify(r.requests));

r = await define('fr', 'prennent');
note(/of prendre/.test(r.gloss || '') && r.gloss.includes('to take'), 'prennent: description and meaning of prendre', JSON.stringify(r));

r = await define('es', 'hablaron');
note(/of hablar/.test(r.gloss || '') && r.gloss.includes('to speak, to talk'), 'hablaron (es): description and meaning of hablar', JSON.stringify(r));

r = await define('fr', 'parlons');
note(r.gloss === 'inflection of parler: to speak', 'parlons: first line only, no trailing colon, then the meaning', JSON.stringify(r.gloss));

r = await define('fr', 'pouvoir');
note(r.gloss === 'can, to be able to' && r.requests.length === 1 && cached(r), 'pouvoir (a lemma): unchanged gloss, one request, cached', JSON.stringify(r));

r = await define('fr', 'maisons');
note(/plural of maison/.test(r.gloss || '') && r.gloss.includes('house') && r.requests.length === 1 && !r.gloss.includes('SHOULD NOT'), 'maisons: lemma in the glossary supplies the meaning without a second request', JSON.stringify(r));

r = await define('fr', 'zerr');
note(r.status === 200 && r.gloss === 'plural of errlemma' && !cached(r), 'lemma lookup HTTP error: 200, description alone, no CDN cache headers', JSON.stringify(r));

r = await define('fr', 'ztime');
note(r.status === 200 && r.gloss === 'plural of hanglemma' && !cached(r), 'lemma lookup timeout: 200, description alone, no CDN cache headers', JSON.stringify(r));

r = await define('fr', 'znone');
note(r.status === 200 && r.gloss === 'plural of emptylemma' && cached(r), 'lemma without a definition: description alone with cache headers', JSON.stringify(r));

r = await define('fr', 'znolink');
note(r.gloss === 'plural of' && r.requests.length === 1, 'no lemma link: description alone, no extra request', JSON.stringify(r));

r = await define('fr', 'zchain');
note(r.gloss === 'plural of chainone' && r.requests.length === 2 && !r.requests.includes('chaintwo'), 'a form-of lemma is not followed: first description alone, at most one extra request', JSON.stringify(r));

r = await define('fr', 'zlong');
const meaning120 = 'a deliberately lengthy meaning that must stay visible ' + 'and keep going '.repeat(20);
const m = meaning120.slice(0, 120);
note(!!r.gloss && r.gloss.length < 300 && r.gloss.endsWith(m), 'long description: meaning (120 chars) intact and gloss under 300 characters', `${r.gloss?.length}: ${r.gloss}`);

if (failures.length) {
	console.log(`\n${failures.length} criteria failed`);
	process.exit(1);
}
