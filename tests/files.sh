#!/bin/bash
# Checks stations.json, the translations and the manifest. No network.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=0

ok() { # what, command...
  local what=$1
  shift
  "$@" >/dev/null && echo "ok    $what" || { echo "FAIL  $what"; failed=1; }
}

groups=$(grep -oP '^var GROUPS = \K.*' Model.js)
streams=$(jq -c '. - ["own"]' <<<"$groups") # own stations are in the user's music folder
ok 'stations: complete and valid' jq -e --argjson groups "$streams" '
  all(.[]; keys == ["group", "id", "name", "url"]
    and (.id | test("^[a-z0-9-]{1,40}$"))
    and (.name | length > 0 and length <= 40)
    and (.url | test("^https://[^\\s]+$"))
    and (.group | IN($groups[])))' stations.json
ok 'stations: nothing twice' jq -e 'all((map(.id), map(.url), map(.name)); length == (unique | length))' stations.json
ok 'stations: every group, in the order of the popup' jq -e --argjson groups "$streams" '
  reduce .[].group as $g ([]; if .[-1] == $g then . else . + [$g] end) == $groups' stations.json
ok 'stations: Qmusic first' jq -e '.[0].id == "qmusic"' stations.json
ok 'more stations: complete, nothing twice, no addresses' jq -e --slurpfile stations stations.json '
  length == 22 and all(.[]; keys == ["name", "uuid"]
    and (.name | test("^[A-Za-z0-9 ]{1,40}$"))
    and (.uuid | test("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$")))
  and all((map(.name) + ($stations[0] | map(.name)), map(.uuid)); length == (unique | length))' more-stations.json
ok 'translations: a title for every group' jq -e --argjson groups "$groups" '
  . as $texts | all($groups[]; $texts["group." + .] != null)' i18n/en.json
ok 'translations: en and nl have the same keys' jq -es '(.[0] | keys) == (.[1] | keys)' i18n/en.json i18n/nl.json
ok 'manifest' omarchy plugin validate "$PWD"

exit $failed
