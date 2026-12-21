# 0001: The hand-written glossary comes before Wiktionary

- **Status:** accepted
- **Date:** 2026-12-21
- **Revisit if:** src/lib/server/lexicon.json stops being a hand-written source of meanings

## Context

`/api/define` checks the French glossary (`src/lib/server/lexicon.json`) for the tapped form and the word, and asks Wiktionary only when neither is there. The glossary holds some inflected forms, such as "parle" ("speaks"), so those never show Wiktionary's form description. Following form-of entries to the lemma raised whether Wiktionary should be asked first for such words.

## Decision

No, Wiktionary does not go ahead of the glossary: the glossary is the hand-written source and stays first. This also holds when looking up the meaning of a lemma that a form-of entry points to.

## Consequences

Words in the glossary need no Wiktionary request. An inflected form listed there shows only its glossary meaning, without a form description. Some glossary meanings fit a lemma loosely, and that is accepted: "voyages" shows "plural of voyage: travels".
