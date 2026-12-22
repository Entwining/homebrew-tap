#!/usr/bin/env bash
set -euo pipefail

# Installs unpublished bottles by name, as a user does, and tests them. Homebrew must select and pour
# the built files, which are put where it would download them. Runs beside the bottles, after
# `brew bottle --merge --write` added them to their formulae.
IFS=, read -ra formulae <<< "$1"
for formula in "${formulae[@]}"; do
  bottle=$(jq -ces --arg formula "$formula" \
    'add[$formula] | {version: .formula.pkg_version} + (.bottle.tags | to_entries[0].value)' ./*.bottle.json)
  # A build leaves its formula installed.
  brew uninstall --formula --force "$formula"
  cache=$(brew --cache --formula "$formula")
  # macOS runners have Bash 3.2, which ignores a failed [[ ]] under set -e.
  [[ "$cache" == *"--$(jq -r .filename <<< "$bottle")" ]] || exit 1
  mkdir -p "$(dirname "$cache")"
  cp "$(jq -r .local_filename <<< "$bottle")" "$cache"
  brew install --formula "$formula"
  printf '%s  %s\n' "$(jq -r .sha256 <<< "$bottle")" "$cache" | shasum -a 256 --check
  brew info --json=v2 --formula "$formula" | jq -e --argjson bottle "$bottle" '
    .formulae[0].installed | length == 1 and .[0].version == $bottle.version and .[0].poured_from_bottle == true'
  jq -e --argjson bottle "$bottle" '.built_on == $bottle.tab.built_on' \
    "$(brew --cellar "$formula")/$(jq -r .version <<< "$bottle")/INSTALL_RECEIPT.json"
  brew test "$formula"
done
