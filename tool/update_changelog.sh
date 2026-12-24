#!/usr/bin/env bash
# Refresh the bundled release history with the GitHub CLI and jq.
set -euo pipefail
cd "$(dirname "$0")/.."

# Finish fetching every page before replacing the offline copy.
history=$(
  gh api --paginate 'repos/Livinglist/Hacki/releases?per_page=100' |
    jq --slurp --exit-status '
      [ .[][] | select(.draft == false) |
        {tag: .tag_name, publishedAt: .published_at, notes: (.body // "" | gsub("\r\n"; "\n"))}
      ] | sort_by(.publishedAt) | select(length > 0)
    '
)
printf '%s\n' "$history" > assets/changelog.json
