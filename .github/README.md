# PR builds

Post one of these exact commands as a new comment in a pull request's
Conversation tab:

| Comment | Result |
| --- | --- |
| `/build-ios` | Run Publish (iOS), including the signed TestFlight upload. |
| `/build-android` | Build signed Android APKs and an AAB, saved as workflow artifacts. |
| `/build` | Run both builds against the same PR head commit. |

The commenter must have write, maintain, or admin access. The PR must be open
and its branch must belong to this repository. Fork PRs cannot access these
signed builds. Each request captures the PR head SHA before starting either
build and passes its branch name into the app; later pushes require another
comment. Editing a comment does not trigger a build, and commands in ordinary
issues or embedded in other text are ignored.

Each accepted request receives a confirmation comment with the selected
platforms, commit SHA, and a link to its **Build PR from comment** GitHub Actions
run. Follow that link to see progress, build logs, and Android artifacts. A failed
authorization job explains why a request was rejected. Existing push and manual
builds still work.

GitHub only listens for `issue_comment` workflows on the default branch. These
commands become available after the workflow is merged into `master`.

## Build branch watermark

Builds from any branch other than exactly `master` display that branch name in a
top-left text watermark at 50% opacity, with no background. It overlays the app
without changing layout or intercepting gestures, even when it overlaps views.
PR commands pass the source branch name alongside the captured commit.
Push and manual builds use the selected branch name. Tag or
detached builds, and builds without branch metadata, display `unknown`.

Local builds can supply the same metadata, for example:

```sh
submodules/flutter/bin/flutter run --dart-define=HACKI_BUILD_BRANCH=feat/my-change
```

Use `--dart-define=HACKI_BUILD_BRANCH=master` for a local master build without the
watermark. The iOS Fastlane lane reads `HACKI_BUILD_BRANCH` from its environment
and passes it to Flutter, independently of the backend configuration.
