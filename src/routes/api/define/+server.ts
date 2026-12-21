import type { RequestHandler } from './$types';
import frenchGlossary from '#lib/server/lexicon.json';
import { pickLang } from '#lib/lang.ts';

const FRENCH_GLOSSARY: Record<string, string> = frenchGlossary;

const CACHE_HEADERS = {
	'cache-control': 'public, max-age=86400, s-maxage=2592000, stale-while-revalidate=86400'
};

const MEANING_LIMIT = 120;

const lookupFrenchGlossary = (word: string | null) =>
	(word && FRENCH_GLOSSARY[word.toLowerCase()]) || null;

const toWiktionaryTitle = (word: string) => word.toLowerCase().replace(/’$/, '').replace(/’/g, "'");

const stripHtmlTags = (html: string) => html.replace(/<[^>]+>/g, '');

const FORM_OF_CLASS = /class="[^"]*\bform-of-definition\b[^"]*"/;

const FORM_OF_LINK =
	/class="[^"]*\bform-of-definition-link\b[^"]*"[^>]*>(?:\s*<(?!a\b)[^>]+>)*\s*<a\b([^>]*)>([\s\S]*?)<\/a>/;

const toFormDescription = (definitionHtml: string) =>
	stripHtmlTags(definitionHtml).split('\n')[0].trim().replace(/\s*:$/, '').slice(0, MEANING_LIMIT);

const toPlainDefinition = (definitionHtml: string) =>
	stripHtmlTags(definitionHtml).slice(0, MEANING_LIMIT);

const TITLE_ATTRIBUTE = /\btitle="([^"]+)"/;

const findFormOfLemma = (definitionHtml: string) => {
	if (!FORM_OF_CLASS.test(definitionHtml)) return null;
	const link = definitionHtml.match(FORM_OF_LINK);

	if (!link) return null;
	const title = link[1].match(TITLE_ATTRIBUTE)?.[1];

	return (title || stripHtmlTags(link[2])).trim() || null;
};

async function fetchWiktionaryDefinition(word: string, language: string) {
	const response = await fetch(
		'https://en.wiktionary.org/api/rest_v1/page/definition/' +
			encodeURIComponent(toWiktionaryTitle(word)),
		{
			headers: { 'user-agent': 'lire-en-francais/0.1 (personal learning app)' },
			signal: AbortSignal.timeout(6000)
		}
	);

	if (!response.ok) throw new Error(`HTTP ${response.status}`);
	const definitionsByLanguage = await response.json();

	const firstDefinitionHtml: string | undefined =
		definitionsByLanguage?.[language]?.[0]?.definitions?.[0]?.definition;

	if (!firstDefinitionHtml) return null;

	if (!FORM_OF_CLASS.test(firstDefinitionHtml)) {
		return { description: toPlainDefinition(firstDefinitionHtml), lemma: null, isFormOf: false };
	}

	return {
		description: toFormDescription(firstDefinitionHtml),
		isFormOf: true,
		lemma: findFormOfLemma(firstDefinitionHtml)
	};
}

async function lookupLemmaMeaning(lemma: string, language: string) {
	const glossaryMeaning = language === 'fr' && lookupFrenchGlossary(lemma);

	if (glossaryMeaning) return glossaryMeaning.slice(0, MEANING_LIMIT);

	const lemmaDefinition = await fetchWiktionaryDefinition(lemma, language);

	if (!lemmaDefinition || lemmaDefinition.isFormOf) return null;

	return lemmaDefinition.description || null;
}

export const GET: RequestHandler = async ({ url }) => {
	const word = (url.searchParams.get('word') || '').trim();
	const tappedForm = url.searchParams.get('form');
	const language = pickLang(url.searchParams.get('lang'));

	if (!word) return Response.json({ gloss: null });

	const glossaryEntry =
		language === 'fr' && (lookupFrenchGlossary(tappedForm) || lookupFrenchGlossary(word));

	if (glossaryEntry) return Response.json({ gloss: glossaryEntry }, { headers: CACHE_HEADERS });

	try {
		const definition = await fetchWiktionaryDefinition(word, language);

		if (!definition) return Response.json({ gloss: null }, { headers: CACHE_HEADERS });

		if (!definition.lemma) {
			return Response.json({ gloss: definition.description }, { headers: CACHE_HEADERS });
		}

		try {
			const meaning = await lookupLemmaMeaning(definition.lemma, language);
			const gloss = meaning ? `${definition.description}: ${meaning}` : definition.description;

			return Response.json({ gloss }, { headers: CACHE_HEADERS });
		} catch {
			return Response.json({ gloss: definition.description });
		}
	} catch {
		return Response.json({ gloss: null });
	}
};
