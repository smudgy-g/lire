# Wiktionary response samples

### Why

/api/define parses the HTML that Wiktionary's definition API returns (src/routes/api/define/+server.ts), but nothing in the repository shows what that HTML looks like. On show-the-meaning-not-just-past-participle-of-for, the planner, coder and reviewer could not confirm the form-of markup their plan depended on, and the tester's mocks guessed at it. Acceptance runs without network, so even with en.wiktionary.org allowlisted for the item sandbox, a check can only use responses that were recorded beforehand.

Reported by the planner on show-the-meaning-not-just-past-participle-of-for as setup friction.

### Outcome

The repository holds real, unedited responses from `https://en.wiktionary.org/api/rest_v1/page/definition/<title>` for the kinds of entry /api/define handles. A README beside them says where each one came from and what it shows, so an agent can read the markup without network.

### Acceptance

- docs/wiktionary/ holds one JSON file per word, named `<lang>-<title>.json`, each the unmodified body of the definition API for that title, for at least:
  - `fr-pouvoir.json`: a French lemma with a plain definition
  - `fr-pu.json`: a French form-of entry ("past participle of pouvoir")
  - `fr-parle.json`: a French form whose entry is "inflection of parler:" followed by a nested list of readings
  - `fr-prennent.json`: a French form-of entry for prendre
  - `es-hablaron.json`: a Spanish form-of entry for hablar
  - `es-hablar.json`: the Spanish lemma it points to
- Each file is valid JSON and has a top-level language key ("fr" or "es") whose first definition is the one the README describes.
- docs/wiktionary/README.md lists each file with the URL it was fetched from, the date fetched, and one line on what it shows (lemma, form-of, or inflection with a nested list). For the form-of samples it quotes the HTML of the first definition, so the `form-of-definition` and `form-of-definition-link` markup can be seen without opening the JSON.
- The README says how to refresh a sample (the curl command, with the same user-agent the endpoint sends) and that the files must not be hand-edited.
- The /api/define line in README.md links to docs/wiktionary/.
- No source file changes. Prettier, ESLint, svelte-check and the build pass.

### Out of scope

- Changing /api/define or the extension.
- Using the samples in tests, or adding a test framework.
- Changing acceptance checks or anything under .factory/.
- Samples for languages other than French and Spanish.

### Implementation plan

1. In the item's sandbox (en.wiktionary.org is on sandbox.allowlist), fetch each title with `curl -sf -H 'user-agent: lire-en-francais/0.1 (personal learning app)' https://en.wiktionary.org/api/rest_v1/page/definition/<title>` and save the body unchanged to docs/wiktionary/<lang>-<title>.json. If a title's first definition is not the kind the acceptance list says, pick another word of that kind and name it in the README instead.
2. Add docs/wiktionary/ to .prettierignore if Prettier would reformat the JSON, so the files stay byte-for-byte as fetched.
3. Write docs/wiktionary/README.md as the acceptance describes.
4. Link it from the /api/define line in README.md.
5. Run Prettier, ESLint, svelte-check and the build.

### Lane

fast lane

### Acceptance mode

off

### Type

Chore
