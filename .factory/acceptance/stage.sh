#!/usr/bin/env bash
# Downloads everything .factory/acceptance/run.sh needs into $ASSETS. Runs with network,
# from the repository root, and writes nothing inside the repository. Safe to run again.
# Node 24 comes with the sandbox, as it does for .factory/sandbox-setup.sh.
set -euo pipefail

: "${ASSETS:?ASSETS must name the assets directory}"

PNPM_VERSION=10.28.0 # keep in step with .factory/sandbox-setup.sh
PLAYWRIGHT_VERSION=1.57.0 # the npm package and the browser image must match
PLAYWRIGHT_IMAGE="mcr.microsoft.com/playwright:v$PLAYWRIGHT_VERSION-noble"
LOCKFILES=(pnpm-lock.yaml)

export CI=true
repo=$PWD
mkdir -p "$ASSETS"
ASSETS=$(cd "$ASSETS" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

log() { echo "stage: $*" >&2; }

# installed_version <package directory>
installed_version() {
	python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$1/package.json" 2>/dev/null || true
}

# npm_tool <directory in $ASSETS> <package> <version>
npm_tool() {
	local dir="$ASSETS/$1"
	if [ "$(installed_version "$dir/node_modules/$2")" = "$3" ]; then
		log "$2 $3 is already staged"
		return
	fi
	log "installing $2 $3"
	rm -rf "$dir"
	mkdir -p "$dir"
	npm install --prefix "$dir" --cache "$tmp/npm-cache" --ignore-scripts --no-audit --no-fund "$2@$3" >&2
}

npm_tool pnpm pnpm "$PNPM_VERSION"
npm_tool playwright playwright-core "$PLAYWRIGHT_VERSION"

# --- Package store ---
if [ -d "$ASSETS/pnpm-store" ] && [ -d "$ASSETS/pnpm-cache" ] &&
	sha256sum --check --status "$ASSETS/lockfiles.sha256" 2>/dev/null; then
	log "the pnpm store is already current"
else
	rm -f "$ASSETS/lockfiles.sha256"
	pnpm="$ASSETS/pnpm/node_modules/.bin/pnpm"
	stores=(--store-dir "$ASSETS/pnpm-store" --cache-dir "$ASSETS/pnpm-cache")
	mkdir -p "$ASSETS/pnpm-store" "$ASSETS/pnpm-cache" "$tmp/fetch" "$tmp/verify"

	# pnpm writes a node_modules next to the lockfile, so work on copies outside the repository.
	cp "$repo/pnpm-lock.yaml" "$repo/pnpm-workspace.yaml" "$tmp/fetch/"
	cp "$repo/package.json" "$repo/pnpm-lock.yaml" "$repo/pnpm-workspace.yaml" "$tmp/verify/"

	log "fetching the locked packages"
	(cd "$tmp/fetch" && "$pnpm" fetch --ignore-scripts "${stores[@]}") >&2
	log "checking that the store is enough for an offline install"
	(cd "$tmp/verify" && "$pnpm" install --offline --frozen-lockfile --ignore-scripts "${stores[@]}") >&2
fi

# --- Browser image ---
image_tar="$ASSETS/playwright-image.tar"
if [ -s "$image_tar" ] && [ "$(cat "$ASSETS/playwright-image.name" 2>/dev/null)" = "$PLAYWRIGHT_IMAGE" ]; then
	log "$PLAYWRIGHT_IMAGE is already staged"
else
	log "pulling $PLAYWRIGHT_IMAGE"
	rm -f "$ASSETS/playwright-image.name" "$image_tar"
	docker pull --quiet --platform linux/amd64 "$PLAYWRIGHT_IMAGE" >&2
	docker save --output "$image_tar.partial" "$PLAYWRIGHT_IMAGE"
	mv "$image_tar.partial" "$image_tar"
	echo "$PLAYWRIGHT_IMAGE" >"$ASSETS/playwright-image.name"
fi

# Last, so that it only exists when everything above is complete.
sha256sum "${LOCKFILES[@]}" >"$ASSETS/lockfiles.sha256"
log "done"
