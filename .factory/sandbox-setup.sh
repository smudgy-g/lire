#!/usr/bin/env bash
# Installs pnpm and the project's locked dependencies in a fresh Flowline sandbox.
# Node 24 and npm come with the sandbox kit.
set -euo pipefail

PNPM_VERSION=10.28.0

export CI=true
export PATH="$HOME/.local/bin:$PATH"

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [ "$("$HOME/.local/bin/pnpm" --version 2>/dev/null || true)" != "$PNPM_VERSION" ]; then
	npm install -g --prefix "$HOME/.local" --cache "$HOME/.npm" --no-audit --no-fund "pnpm@$PNPM_VERSION"
fi

# The store must stay outside the repository.
pnpm install --frozen-lockfile --store-dir "$HOME/.pnpm-store"

# Generates the tsconfig that tsconfig.json extends; ESLint and svelte-check need it.
pnpm exec svelte-kit sync
