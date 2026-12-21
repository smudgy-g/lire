// Preloaded into the app server: stands in for en.wiktionary.org, which is unreachable offline.
import { appendFileSync } from 'node:fs';

const realFetch = globalThis.fetch;
const form = (text, lemma, extra = '') =>
	`<span class="form-of-definition use-with-mention">${text}${
		lemma ? ` <span class="form-of-definition-link"><a rel="mw:WikiLink" href="./${lemma}" title="${lemma}">${lemma}</a></span>` : ''
	}${extra}</span>`;
const entry = (lang, definition) => ({
	[lang]: [{ partOfSpeech: 'Verb', language: lang, definitions: [{ definition }] }]
});
const LONG_FORM = 'plural, feminine, and otherwise exceedingly elaborate ' + 'grammatical description '.repeat(14) + 'of';
const LONG_MEANING = 'a deliberately lengthy meaning that must stay visible ' + 'and keep going '.repeat(20);

const PAGES = {
	pu: entry('fr', form('past participle of', 'pouvoir')),
	pouvoir: entry('fr', 'can, to be able to'),
	prennent: entry('fr', form('third-person plural present indicative of', 'prendre')),
	prendre: entry('fr', 'to take'),
	hablaron: entry('es', form('third-person plural preterite indicative of', 'hablar')),
	hablar: entry('es', 'to speak, to talk'),
	parlons: entry(
		'fr',
		`<span class="form-of-definition use-with-mention">inflection of <span class="form-of-definition-link"><a rel="mw:WikiLink" href="./parler" title="parler">parler</a></span>:</span>\n<ol><li>first-person singular present indicative</li>\n<li>third-person singular present subjunctive</li></ol>`
	),
	parler: entry('fr', 'to speak'),
	maisons: entry('fr', form('plural of', 'maison')),
	maison: entry('fr', 'WIKTIONARY MAISON SHOULD NOT BE USED'),
	zerr: entry('fr', form('plural of', 'errlemma')),
	ztime: entry('fr', form('plural of', 'hanglemma')),
	znone: entry('fr', form('plural of', 'emptylemma')),
	emptylemma: {},
	znolink: entry('fr', form('plural of', null)),
	zchain: entry('fr', form('plural of', 'chainone')),
	chainone: entry('fr', form('plural of', 'chaintwo')),
	chaintwo: entry('fr', 'THE END OF THE CHAIN'),
	zlong: entry('fr', form(LONG_FORM, 'longlemma')),
	longlemma: entry('fr', LONG_MEANING)
};

globalThis.fetch = async (input, init) => {
	const url = String(input instanceof Request ? input.url : input);
	const match = url.match(/^https:\/\/en\.wiktionary\.org\/api\/rest_v1\/page\/definition\/(.+)$/);
	if (!match) return realFetch(input, init);
	const title = decodeURIComponent(match[1]);
	appendFileSync(process.env.MOCK_LOG, title + '\n');
	if (title === 'errlemma') return new Response('boom', { status: 500 });
	if (title === 'hanglemma') {
		return new Promise((_, reject) => {
			const signal = init?.signal;
			const fail = () => reject(signal.reason ?? new Error('aborted'));
			if (!signal) return;
			if (signal.aborted) fail();
			else signal.addEventListener('abort', fail);
		});
	}
	if (PAGES[title]) return Response.json(PAGES[title]);
	return new Response('not found', { status: 404 });
};
