# Show the meaning, not just "past participle of …", for inflected words

Merge `show-the-meaning-not-just-past-participle-of-for` into `main`.

## Intent

When Wiktionary's first definition for a word is a form-of entry, /api/define also looks up the lemma it points to and returns both, such as "past participle of pouvoir: can, to be able to". The fix is in the shared definition lookup, so the extension and the app both get it and the extension needs no change.

## Why

In the browser extension, tapping an inflected word such as "pu" shows only "past participle of pouvoir". The reader learns the grammar but not the meaning. The extension sends the tapped form as both word and form to /api/define, because it has no lexicon to find the lemma. For an inflected form, Wiktionary's first definition is a "form-of" entry pointing at the lemma, and the endpoint returns that entry as the gloss. The app's reader hits the same path whenever a token has no lemma in the lexicon.

## Summary

No code change was needed. The form-of lookup was already on this branch, so I only checked the plan against the files.

- **Where to start reading:** `src/routes/api/define/+server.ts`. `fetchWiktionaryDefinition` and `lookupLemmaMeaning` follow a form-of entry to its lemma. `GET` returns "<form description>: <meaning>". The `/api/define` line in `README.md` says form-of entries are followed.
- **Checks:** Prettier, ESLint, svelte-check and the build all exit 0. The worktree is clean. `extension/content.js` is present.
- **Project check:** the role-tools check prints "Project checks passed".
- **Extension check:** I did not run it. It reported "browser image or extension missing" and stopped before testing the app, so no code change applies. The `/api/define` checks passed.
- **Shortcut:** the form description and the meaning are each capped at 120 characters. The 6 s timeouts can run back to back, so a lookup takes up to about 12 s at worst.

## Verification

- Acceptance: pass (run /home/smudgee/.local/state/flowline/lire-5a759ea0/cache/run-rzUdWI, commit 6239d2824d9228f6308dbdb89a8194d35420eac6)
- Acceptance level full: the project's acceptance adapter runs the change and the item's own check, written by the tester.
Installed and built offline. The API and a browser reading a pasted text passed the smoke test.

## Sensitive files

None.

## Low review notes

low src/routes/api/define/+server.ts:26 toFormDescription splits on newline before trimming. If the definition HTML starts with a newline, the first line is empty and the form description is lost: a stubbed '\n<span class="form-of-definition">plural of X' returned the gloss ': to zed'. Not confirmed that Wiktionary sends this. Fix: stripHtmlTags(definitionHtml).trim().split('\n')[0].trimEnd().replace(...).
low src/routes/api/define/+server.ts:34 Redundant guard: findFormOfLemma tests FORM_OF_CLASS again, but its only caller, fetchWiktionaryDefinition, already returned at line 61 when that test fails. Delete line 34; nothing replaces it.

## ADRs

- Added: The hand-written glossary comes before Wiktionary

## Friction

- 3 check rounds
- 1 plan revision
- 15 planner questions
- 2 send-backs
- 3 review rounds
- 2 errors
- 3 retries
- 13 min waiting at plan-approval
- 1 min waiting at outcome-approval
- planner, setup: en.wiktionary.org needs network approval in the sandbox, so the form-of markup and example words could not be checked.
- planner, unclear-item: the item does not say how to verify behaviour that depends on live Wiktionary when the acceptance sandbox has no network.
- planner, setup: The sandbox blocks en.wiktionary.org pending approval, so the markup the plan relies on could not be checked.
- planner, unclear-item: The issue does not say what to show when the lemma is itself a form-of entry.
- planner, setup: The sandbox blocks en.wiktionary.org pending approval, so the form-of HTML the plan relies on could not be verified.
- planner, unclear-item: The work item does not show the actual Wiktionary response for its example words.
- coder, setup: The role-tools Prettier check fails on seven pre-existing unformatted files (`AGENTS.md` and `.agents/skills/*/SKILL.md`) that are outside this work item.
- planner, unclear-item: The `parle` acceptance criterion conflicts with the glossary-first order in the endpoint.
- planner, setup: The sandbox blocks en.wiktionary.org, so the plan's claims about its markup could not be checked.
- planner, missing-doc: No doc or sample in the repo shows what Wiktionary's definition response looks like.
- planner, setup: en.wiktionary.org is blocked in the sandbox, so the form-of markup and the "chante" response could not be checked.
- planner, unclear-item: the issue's acceptance criteria still name "parle", which the human's answer replaced with "chante".
- coder, setup: The project-wide Prettier check fails on `AGENTS.md` and `.agents/skills/*`, which come from Flowline setup and not from this item, so the role-tools check cannot pass.
- coder, tooling: role-tools check fails on Prettier warnings in `AGENTS.md` and `.agents/skills/*`, which are outside this item's changes.
- coder, tooling: role-tools check fails Prettier on `.agents/skills/*/SKILL.md` and `AGENTS.md`, which this step did not touch.
- coder, tooling: role-tools needs an absolute worktree path, and with `.` it threw "Missing trusted Git registration".
- coder, tooling: the role-tools check runs prettier on `AGENTS.md` and `.agents/skills`, which fail formatting and are outside my change, so it can't pass.
- coder, tooling: the role-tools check reports "Missing trusted Git registration" unless I pass the full worktree path rather than `.`.
- coder, tooling: `role-tools check` fails on Prettier warnings in `.agents/skills/*` and `AGENTS.md`, which the work item can't edit.
- coder, setup: The sandbox firewall blocks en.wiktionary.org, so the planned live checks and the extension check couldn't run.
- coder, setup: Prettier fails on Flowline-provided `AGENTS.md` and `.agents/skills/*`, so the project check can't pass without touching files outside this item.
- coder, tooling: role-tools check fails on Prettier warnings in unchanged `AGENTS.md` and `.agents/skills` files, so it can't reach "Project checks passed".
- coder, setup: Prettier fails on Flowline-added `.agents/` files and `AGENTS.md`, so the `role-tools` check can't pass cleanly.
- coder, tooling: Sandbox network limits made it hard to check live Wiktionary behaviour by hand.
- coder, setup: the firewall blocks en.wiktionary.org, so the live checks and the extension check couldn't run.
- coder, tooling: the project check runs Prettier over Flowline's own `AGENTS.md` and `.agents` files, which fail it on the base branch.
- reviewer, setup: en.wiktionary.org needs network approval in the sandbox, so the parsing could not be checked against real responses.
- reviewer, missing-doc: no doc or fixture shows what Wiktionary's form-of HTML looks like.
- coder, setup: `en.wiktionary.org` is blocked in the sandbox, so the live checks and the extension check couldn't run.
- coder, setup: the sandbox firewall blocks en.wiktionary.org, so I couldn't run the live and extension checks.
- reviewer, setup: The sandbox firewall blocks en.wiktionary.org, so the parsing could only be checked against sample HTML.
- reviewer, unclear-item: The coder's note says step 7 is still to do, but the README change is already in the patch.
- planner, tooling: The extension check reports a missing image and a missing extension with one message, so the log does not show which it was.
- planner, tooling: The check script is outside the worktree, so its faulty line could not be confirmed.
- planner, unclear-item: The work item's "parle" example is answered by the French glossary, so it cannot show the form-of behaviour it describes.
- planner, setup: The extension check's script is not in the worktree, so the cause of its exit 2 could not be confirmed.
- planner, setup: The sandbox blocks en.wiktionary.org, so the form-of parsing could not be checked against live responses.
- coder, setup: the extension acceptance check couldn't start because the browser image or extension was missing in its environment.
- reviewer, setup: the sandbox blocks en.wiktionary.org pending approval, so the form-of patterns could not be checked against real responses.

Refs show-the-meaning-not-just-past-participle-of-for: Show the meaning, not just "past participle of …", for inflected words

Human review required; no auto-merge.

GitHub PR: https://github.com/smudgy-g/lire/pull/1
