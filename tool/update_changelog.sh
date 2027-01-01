#!/usr/bin/env bash
# Update one published release without replacing the app's curated notes.
set -euo pipefail
cd "$(dirname "$0")/.."

published_release() {
  if [[ -n "${GITHUB_EVENT_PATH:-}" ]]; then
    jq -e '.release' "$GITHUB_EVENT_PATH"
  else
    gh api repos/Livinglist/Hacki/releases/latest
  fi
}

history=$(
  published_release |
    jq -e --slurpfile existing assets/changelog.json '
      if .draft or (.tag_name | length == 0) or (.published_at | length == 0)
      then error("Expected a published release with a tag and date") else . end |
      . as $release |
      (.tag_name | ltrimstr("v")) as $version |
      $existing[0] |
      (map(.tag | ltrimstr("v")) | indices($version)) as $matches |
      if ($matches | length) == 1 then
        .[$matches[0]].publishedAt = $release.published_at
      elif ($matches | length) == 0 then
        # Insert in publication order, before any upcoming releases.
        (map(.publishedAt == null or .publishedAt > $release.published_at) | index(true) // length) as $at |
        .[:$at] + [{
          tag: $release.tag_name,
          publishedAt: $release.published_at,
          notes: ($release.body // "" | gsub("\r\n"; "\n"))
        }] + .[$at:]
      else
        error("Multiple changelog entries match " + $release.tag_name)
      end
    '
)
printf '%s\n' "$history" > assets/changelog.json
