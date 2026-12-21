#!/usr/bin/env bash
# Builds the pushed commit offline, smoke-tests the built app and runs the acceptance checks.
# Prints one JSON verdict on stdout; everything else goes to stderr.
# Exit 0: a verdict, pass or fail. Exit 2: the adapter could not run (stale or broken assets).
#
# Each check gets, besides the toolchain on PATH:
#   APP_URL             the running app (vite preview of the production build)
#   PROJECT_DIR         the unpacked, built project
#   PLAYWRIGHT_IMAGE    a loaded Docker image with Playwright's browsers
#   PLAYWRIGHT_MODULES  a node_modules directory holding the matching playwright-core
# A check drives a browser on the running app like this (the sandbox itself has no network):
#   docker run --rm --init --network host --user "$(id -u):$(id -g)" -e HOME=/tmp -e APP_URL \
#     -v "$PWD:/check:ro" -v "$PLAYWRIGHT_MODULES:/check-modules/node_modules:ro" \
#     "$PLAYWRIGHT_IMAGE" node /check/browser.mjs
# where browser.mjs imports /check-modules/node_modules/playwright-core/index.mjs. The app's pages
# link to Google Fonts, so abort requests to other hosts with page.route().
set -euo pipefail

exec 3>&1 1>&2 # only the verdict goes to the real stdout

: "${PROJECT_ARCHIVE:?}" "${COMMIT:?}" "${ASSETS:?}" "${CHECKS:?}"

PORT=4173
CHECK_TIMEOUT=600

log() { echo "acceptance: $*"; }
cannot_run() {
	echo "$*" >&2
	exit 2
}

work=$(mktemp -d "$HOME/acceptance-XXXXXX")
app="$work/project"
logs="$work/logs"
app_pid=
cleanup() {
	if [ -n "$app_pid" ]; then
		kill "$app_pid" 2>/dev/null || true
		wait "$app_pid" 2>/dev/null || true
	fi
	chmod -R u+w "$work" 2>/dev/null || true
	rm -rf "$work" || true
}
trap cleanup EXIT

mkdir -p "$app" "$logs"
: >"$work/checks.tsv"
: >"$work/detail.txt"

# verdict true|false: prints the JSON from detail.txt and checks.tsv, and ends the run.
verdict() {
	python3 -I - "$COMMIT" "$1" "$work/detail.txt" "$work/checks.tsv" >&3 <<'PY'
import json, sys
commit, passed, detail, checks = sys.argv[1:]
with open(detail, encoding="utf-8", errors="replace") as f:
    text = f.read().strip()
with open(checks, encoding="utf-8", errors="replace") as f:
    results = dict(line.rstrip("\n").split("\t") for line in f)
print(json.dumps({"commit": commit, "pass": passed == "true", "detail": text, "checks": results}))
PY
	exit 0
}

# failed <what> <log file>: adds a failure and the end of its output to the detail.
pass=true
failed() {
	pass=false
	{
		echo "$1:"
		tail -n 30 "$2" | tail -c 3000
		echo
	} >>"$work/detail.txt"
}

# --- Unpack the project and check the assets ---
tar -xf "$PROJECT_ARCHIVE" -C "$app" || cannot_run "Could not unpack $PROJECT_ARCHIVE"

[ -f "$ASSETS/lockfiles.sha256" ] || cannot_run "Assets are missing: run flowline assets"
(cd "$app" && sha256sum --check --quiet "$ASSETS/lockfiles.sha256") ||
	cannot_run "Assets are stale: run flowline assets"

export CI=true
export PATH="$ASSETS/pnpm/node_modules/.bin:$PATH"
export NO_PROXY="${NO_PROXY:+$NO_PROXY,}localhost,127.0.0.1"
export no_proxy="$NO_PROXY"
export PLAYWRIGHT_MODULES="$ASSETS/playwright/node_modules"
PLAYWRIGHT_IMAGE=$(cat "$ASSETS/playwright-image.name") || cannot_run "The browser image is not staged"
export PLAYWRIGHT_IMAGE

# --- Install offline ---
log "installing"
# pnpm writes to its store and cache, and $ASSETS is read-only.
cp -R "$ASSETS/pnpm-store" "$ASSETS/pnpm-cache" "$work/" || cannot_run "Could not copy the pnpm store"
chmod -R u+w "$work/pnpm-store" "$work/pnpm-cache"
(cd "$app" && pnpm install --offline --frozen-lockfile \
	--store-dir "$work/pnpm-store" --cache-dir "$work/pnpm-cache") ||
	cannot_run "The offline install failed: run flowline assets"

log "loading $PLAYWRIGHT_IMAGE"
docker load --quiet --input "$ASSETS/playwright-image.tar" || cannot_run "Could not load the browser image"

# --- Build ---
log "building"
if ! (cd "$app" && pnpm run build) >"$logs/build.log" 2>&1; then
	cat "$logs/build.log"
	failed "The build failed" "$logs/build.log"
	verdict false
fi

# --- Start the built app; it keeps running for the checks ---
export APP_URL="http://127.0.0.1:$PORT"
vite="$app/node_modules/vite/bin/vite.js"
log "starting the app on $APP_URL"
(cd "$app" && exec node "$vite" preview --host 127.0.0.1 --port "$PORT" --strictPort) \
	>"$logs/app.log" 2>&1 </dev/null 3>&- &
app_pid=$!

started=false
for _ in $(seq 60); do
	if curl --silent --fail --max-time 5 --output /dev/null "$APP_URL/"; then
		started=true
		break
	fi
	kill -0 "$app_pid" 2>/dev/null || break
	sleep 1
done
if [ "$started" != true ]; then
	cat "$logs/app.log"
	failed "The built app did not serve / within 60 seconds" "$logs/app.log"
	verdict false
fi

# --- Smoke test: the API ---
api_smoke() {
	local article gloss
	article=$(curl --silent --show-error --fail --max-time 30 --header 'content-type: application/json' \
		--data '{"lang":"fr","text":"La maison est grande."}' "$APP_URL/api/article") || return 1
	python3 -I -c '
import json, sys
words = [t for p in json.loads(sys.argv[1])["paragraphs"] for t in p if t.get("isWord")]
assert any(t["text"] == "maison" and t.get("level") is not None for t in words), "no level for maison: " + sys.argv[1]
' "$article" || return 1
	# In the bundled glossary, so it needs no network.
	gloss=$(curl --silent --show-error --fail --max-time 30 "$APP_URL/api/define?lang=fr&word=maison") || return 1
	python3 -I -c '
import json, sys
assert json.loads(sys.argv[1]).get("gloss"), "no gloss for maison: " + sys.argv[1]
' "$gloss" || return 1
}
log "smoke-testing the API"
if ! api_smoke >"$logs/api.log" 2>&1; then
	cat "$logs/api.log"
	failed "The API smoke test failed" "$logs/api.log"
fi

# --- Smoke test: the pages in a real browser ---
# The container has no network, not even the sandbox's localhost, so it serves the build itself.
mkdir "$work/smoke"
cat >"$work/smoke/smoke.mjs" <<'JS'
import { spawn } from 'node:child_process';
import { chromium } from '/smoke-modules/node_modules/playwright-core/index.mjs';

const [vite, port] = process.argv.slice(2);
const base = `http://127.0.0.1:${port}`;

const server = spawn(
	process.execPath,
	[vite, 'preview', '--host', '127.0.0.1', '--port', port, '--strictPort'],
	{ stdio: ['ignore', 'inherit', 'inherit'] }
);

async function waitForServer() {
	for (let attempt = 0; attempt < 60; attempt++) {
		if (server.exitCode !== null) throw new Error('vite preview exited');
		if (await fetch(base).then((response) => response.ok, () => false)) return;
		await new Promise((resolve) => setTimeout(resolve, 500));
	}
	throw new Error('vite preview did not start in the browser container');
}

let status = 1;
try {
	await waitForServer();
	const browser = await chromium.launch({ args: ['--disable-dev-shm-usage'] });
	const page = await browser.newPage();
	page.setDefaultTimeout(30000);
	const pageErrors = [];
	page.on('pageerror', (error) => pageErrors.push(String(error.stack || error)));
	// Google Fonts is linked from every page and unreachable here.
	await page.route((url) => url.hostname !== '127.0.0.1', (route) => route.abort());

	console.log('opening the main page');
	await page.goto(base, { waitUntil: 'domcontentloaded' });
	await page.locator('h1').first().waitFor();
	// Only client-side code clears this, so it shows that the page hydrated.
	await page.locator('[aria-busy="false"]').first().waitFor();

	console.log('reading a pasted text');
	await page.locator('nav a[href$="read"]').click();
	await page.locator('textarea').fill('La maison est grande.');
	await page.locator('form button[type="submit"]').click();
	await page.locator('article').getByText('maison', { exact: true }).click();
	await page.getByText('house', { exact: true }).waitFor();

	if (pageErrors.length) throw new Error(`uncaught errors in the page:\n${pageErrors.join('\n')}`);
	console.log('browser smoke test passed');
	status = 0;
} catch (error) {
	console.error(error);
}
server.kill();
process.exit(status);
JS

log "smoke-testing the pages in a browser"
code=0
timeout --kill-after=10 240 docker run --rm --init --network none --user "$(id -u):$(id -g)" \
	-e HOME=/tmp -e CI=true \
	-v "$app:$app" -w "$app" \
	-v "$work/smoke:/smoke:ro" -v "$PLAYWRIGHT_MODULES:/smoke-modules/node_modules:ro" \
	"$PLAYWRIGHT_IMAGE" node /smoke/smoke.mjs "$vite" "$PORT" \
	>"$logs/browser.log" 2>&1 || code=$?
cat "$logs/browser.log"
case $code in
0) ;;
125 | 126 | 127) cannot_run "Could not start the browser container (exit $code)" ;;
*) failed "The browser smoke test failed (exit $code)" "$logs/browser.log" ;;
esac

if [ "$pass" = true ]; then
	echo "Installed and built offline. The API and a browser reading a pasted text passed the smoke test." \
		>>"$work/detail.txt"
fi

# --- Checks for this project's work items ---
export PROJECT_DIR="$app"
shopt -s nullglob
for run in "$CHECKS"/*/run; do
	dir=$(dirname "$run")
	name=$(basename "$dir")
	log "running check $name"
	code=0
	(cd "$dir" && exec timeout --kill-after=10 "$CHECK_TIMEOUT" ./run) \
		>"$logs/check.log" 2>&1 </dev/null 3>&- || code=$?
	cat "$logs/check.log"
	case $code in
	0) result=pass ;;
	1) result=fail ;;
	*) result=error ;;
	esac
	printf '%s\t%s\n' "$name" "$result" >>"$work/checks.tsv"
	if [ "$result" != pass ]; then
		failed "Check $name: $result (exit $code)" "$logs/check.log"
	fi
done

verdict "$pass"
