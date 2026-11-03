#!/usr/bin/env bash
# End-to-end check through the real path: localhost -> kind port map ->
# Traefik -> Service -> TiTiler pod -> COG in S3 (SeaweedFS).
set -euo pipefail

BASE_URL="${BASE_URL:-http://titiler.localtest.me:8080}"
COG="${COG:-s3://rasters/worldclim/bio1.tif}"
fail=0

check() { # name, url, expected content-type prefix
  local name="$1" url="$2" want="$3" code ctype
  read -r code ctype < <(curl -sS -o /dev/null --retry 5 --retry-delay 2 --retry-all-errors \
                           -w '%{http_code} %{content_type}\n' "$url")
  if [[ "$code" == "200" && "$ctype" == "$want"* ]]; then
    printf '  \033[32mPASS\033[0m %-8s %s\n' "$name" "$ctype"
  else
    printf '  \033[31mFAIL\033[0m %-8s code=%s type=%s\n         %s\n' "$name" "$code" "$ctype" "$url"
    fail=1
  fi
}

echo "Smoke testing $BASE_URL"
check health "$BASE_URL/healthz"                                         application/json
check info   "$BASE_URL/cog/info?url=$COG"                               application/json
check tile   "$BASE_URL/cog/tiles/WebMercatorQuad/2/1/1.png?url=$COG&rescale=-30,30&colormap_name=rdylbu_r" image/png
check map    "$BASE_URL/cog/WebMercatorQuad/map.html?url=$COG"           text/html

# The data should really be global WorldClim, not an empty file.
bounds=$(curl -sS "$BASE_URL/cog/info?url=$COG" | python3 -c 'import sys,json; print(json.load(sys.stdin)["bounds"])')
echo "  bounds   $bounds"

exit $fail
