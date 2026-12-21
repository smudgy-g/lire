# Show the meaning, not just "past participle of …", for inflected words

### Why

In the browser extension, tapping an inflected word such as "pu" shows only "past participle of pouvoir". The reader learns the grammar but not the meaning. The extension sends the tapped form as both word and form to /api/define, because it has no lexicon to find the lemma. For an inflected form, Wiktionary's first definition is a "form-of" entry pointing at the lemma, and the endpoint returns that entry as the gloss. The app's reader hits the same path whenever a token has no lemma in the lexicon.

### Outcome

When Wiktionary's first definition for a word is a form-of entry, /api/define also looks up the lemma it points to and returns both, such as "past participle of pouvoir: can, to be able to". The fix is in the shared definition lookup, so the extension and the app both get it and the extension needs no change.

### Acceptance

- GET /api/define?lang=fr&word=pu&form=pu returns a gloss with both "past participle of pouvoir" and pouvoir's meaning (for example "can, to be able to").
- GET /api/define?lang=fr&word=prennent&form=prennent returns a gloss with both the form description ("… of prendre") and prendre's meaning.
- A Spanish inflected form (for example lang=es&word=hablaron) returns its form description together with the lemma's meaning.
- A form whose Wiktionary entry spans several lines (for example "parle": "inflection of parler:" followed by its readings) returns only the first line, without its trailing colon, then the meaning: "inflection of parler: <meaning>".
- A lemma such as "pouvoir" returns the same gloss as before, with no second lookup.
- When the lemma is in the French glossary (src/lib/server/lexicon.json), its glossary entry is used as the meaning, with no second Wiktionary request.
- When the second lookup fails (timeout or HTTP error), the response is 200 with the form description alone, sent without the CDN cache headers.
- When the second lookup succeeds but finds no definition, the response is the form description alone, sent with the usual cache headers.
- When the form-of entry has no lemma link, the response is the form description alone.
- At most one extra Wiktionary request is made per lookup. When the lemma's own first definition is also a form-of entry, it is not followed and counts as nothing found: the response is the first form description alone.
- The form description and the meaning are capped separately (the meaning at 120 characters, as today), so a long description never cuts off the meaning; the combined gloss stays under 300 characters.
- In the extension, tapping "pu" on a French page shows the form description and the meaning in the popover.
- Prettier, ESLint, svelte-check and the build pass.

### Out of scope

- Changing the extension code or giving it a lexicon.
- Showing several meanings, parts of speech or a richer popover layout.
- Changing which definition Wiktionary's other senses would give for words that are not form-of entries.
- Adding a test framework.

### Implementation plan

1. In src/routes/api/define/+server.ts, have fetchWiktionaryDefinition keep the raw HTML of the first definition. If it has the `form-of-definition` class, take the lemma from the link inside `form-of-definition-link`: its title attribute first, falling back to its text. Keep parsing with regular expressions, as the endpoint does now; do not bring in linkedom, so the endpoint stays small and fast to start (README.md). No lemma link found: return the description alone.
2. The form description is the first line of the stripped text, with any trailing colon removed ("inflection of parler:" becomes "inflection of parler").
3. Look up the lemma's meaning: the French glossary first when lang is fr, otherwise one more Wiktionary request through the same function, which does not follow a second form-of entry; a lemma whose first definition is itself form-of counts as nothing found.
4. Return "<form description>: <lemma meaning>" when the meaning is found, else the description alone. Cap the description and the meaning separately (meaning at 120 characters, as today) so the meaning is never cut off by a long description.
5. Caching follows the endpoint's existing rule, where errors are uncached and answers cached: if the second lookup throws (timeout or HTTP error), send the description-only response without CACHE_HEADERS; if it answers with no definition, send it with CACHE_HEADERS. The two 6 s timeouts in a row (about 12 s at worst) are accepted.
6. Check by hand with pnpm dev: pu, prennent, parle, a Spanish form (hablaron), pouvoir, a lemma in the French glossary (maisons → maison), a failed second lookup, and a lemma that is itself a form-of entry. Check the extension against localhost as the README describes, then revert the temporary edits to extension/background.js and extension/manifest.json, since extension changes are out of scope. Run Prettier, ESLint, svelte-check and the build.
7. Update the /api/define line in README.md to say it follows form-of entries to the lemma.

### Lane

fast lane

### Acceptance mode

full

### Type

Bug

## comment

Draft PR: file:///home/smudgee/Projects/lire/.factory/delivered/show-the-meaning-not-just-past-participle-of-for.md
