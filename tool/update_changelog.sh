#!/usr/bin/env bash
# Refresh the bundled release history with the GitHub CLI and jq.
set -euo pipefail
cd "$(dirname "$0")/.."

# Keep local, undated notes until GitHub publishes the corresponding tag.
history=$(
  gh api --paginate 'repos/Livinglist/Hacki/releases?per_page=100' |
    jq --slurp --exit-status --slurpfile existing assets/changelog.json '
      [ .[][] | select(.draft == false) |
        {tag: .tag_name, publishedAt: .published_at, notes: (.body // "" | gsub("\r\n"; "\n"))}
      ] | sort_by(.publishedAt) | select(length > 0) as $published |
      $published + [
        $existing[0][] | select(.publishedAt == null) |
        (.tag | ltrimstr("v")) as $version |
        select(all($published[]; (.tag | ltrimstr("v")) != $version))
      ]
    '
)
printf '%s\n' "$history" > assets/changelog.json
