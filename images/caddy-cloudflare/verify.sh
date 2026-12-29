#!/usr/bin/env bash
# Verify the loaded Caddy artifact without contacting the registry.
set -euo pipefail

: "${IMAGE_REF:?IMAGE_REF is required}"
: "${EXPECTED:?EXPECTED is required}"

out=$(docker run --rm --entrypoint caddy "$IMAGE_REF" version)
printf '%s\n' "$out"
first=$(head -n1 <<<"$out" | awk '{print $1}')
if [[ "$first" != "v$EXPECTED" ]]; then
	echo "built binary reports '$first', want 'v$EXPECTED'" >&2
	exit 1
fi
mods=$(docker run --rm --entrypoint caddy "$IMAGE_REF" list-modules)
# A dropped DNS plugin still builds and reports the right version.
grep -qxF 'dns.providers.cloudflare' <<<"$mods"
