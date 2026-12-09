---
name: pull-requests
description: Use when creating or updating a pull request in Hacki, including its title and description.
---

# Pull requests

Before creating or renaming a PR, inspect several recent human-authored PR
titles in this repository and follow their established pattern. Exclude bot
dependency updates when inferring the convention.

The current title pattern is `<type>: <short description>` or
`<type>(<scope>): <short description>`:

- Use a lowercase type, such as `fix`, `feat`, or `chore`, matching the change.
- An optional scope must start with a lowercase letter or digit and contain
  only lowercase letters, digits, `.`, `_`, `/`, or `-`, such as `flutter` or
  `deps`.
- Start the description in lowercase, preserving proper names such as Flutter.
- Describe the final change concisely; do not use a sentence-style title without
  the type prefix or append a PR number.

Examples from existing PRs:

- `fix: use upstream stable tags for Flutter version bumps` (#940)
- `feat: enhanced navigation buttons` (#935)
- `chore: bump Flutter version to 3.50.0` (#934)

The [PR Title Check](../../../.github/workflows/pr_title_check.yml) workflow
checks the prefix, a nonempty single-line description without surrounding
whitespace, and the absence of an appended PR number. Description capitalization
remains authoring guidance so proper names stay valid. The check runs when a PR
is opened, edited, reopened, updated with commits, or marked ready for review.

Write the description around the final behavior and relevant validation. When
the scope changes, update the title and description to match. Verify the saved
PR title follows the repository convention before reporting the PR link.
