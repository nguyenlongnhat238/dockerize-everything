#!/usr/bin/env bash
# Parse every Compose file, with placeholder values for the required variables.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Every `${NAME:?...}` gets a throwaway value.
# The pattern matches a literal dollar sign.
# shellcheck disable=SC2016
while IFS= read -r name; do
  export "$name=placeholder"
done < <(grep -rhoE '\$\{[A-Z_]+:\?' -- */compose*.yml | tr -d '${:?' | sort -u)

for file in */compose*.yml; do
  echo "$file"
  case "$file" in
    */compose.tls.yml) docker compose -f "${file%/*}/compose.prod.yml" -f "$file" config -q ;;
    *) docker compose -f "$file" config -q ;;
  esac
done
