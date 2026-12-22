#!/bin/sh
# Runs the image and checks the Cache-Control header nginx sends for each kind of file a
# documentation site serves. The location regexes in default.conf decide these headers, and a
# regex that misses a file only shows as a slower site, never as an error.
set -eu
IMAGE=${1:-vshn-nginx:test}
SITE=$(mktemp -d)
CID=
# remove only the container this run created, never one that happens to share a name
trap '[ -z "$CID" ] || docker rm -f "$CID" >/dev/null 2>&1; rm -rf "$SITE"' EXIT
mkdir -p "$SITE/_/css" "$SITE/_/font" "$SITE/pagefind/index" "$SITE/pagefind/fragment" "$SITE/pagefind/filter"
for f in index.html _/css/site-61dfda19.css _/font/roboto.woff2 \
  pagefind/index/en_1a2b3c4.pf_index pagefind/fragment/en_5d6e7f8.pf_fragment \
  pagefind/filter/en_9a8b7c6.pf_filter pagefind/pagefind.en_154ac259ef.pf_meta \
  pagefind/pagefind.js pagefind/pagefind-entry.json pagefind/wasm.en.pagefind; do
  echo x > "$SITE/$f"
done
chmod -R a+rX "$SITE"
CID=$(docker run -d -p 127.0.0.1::8080 -v "$SITE:/usr/share/nginx/html:ro" "$IMAGE")
# a free port Docker picked, so the test never talks to something else listening on the host
URL=http://$(docker port "$CID" 8080/tcp | head -1)
i=0; until curl -fs -o /dev/null $URL/index.html; do i=$((i+1)); [ $i -lt 20 ] || exit 1; sleep 0.5; done

fail=0
check() {
  got=$(curl -sI "$URL/$1" | tr -d '\r' | grep -i '^cache-control:' | sed 's/^[^:]*: //' | paste -sd '|' -)
  case "$got" in
    *"$2"*) echo "ok    $1: $got" ;;
    *) echo "FAIL  $1: '$got', expected '$2'"; fail=1 ;;
  esac
}
check index.html 'max-age=300, must-revalidate'
check _/css/site-61dfda19.css 'public, immutable'
check _/font/roboto.woff2 'max-age=604800'
check pagefind/index/en_1a2b3c4.pf_index 'public, immutable'
check pagefind/fragment/en_5d6e7f8.pf_fragment 'public, immutable'
check pagefind/filter/en_9a8b7c6.pf_filter 'public, immutable'
check pagefind/pagefind.en_154ac259ef.pf_meta 'public, immutable'
check pagefind/pagefind.js 'max-age=300, must-revalidate'
check pagefind/pagefind-entry.json 'max-age=300, must-revalidate'
check pagefind/wasm.en.pagefind 'max-age=300, must-revalidate'
exit $fail
