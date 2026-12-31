# Hacki app architecture

Hacki is a Flutter client for Hacker News (HN). It reads HN directly and can
run without a Hacki server. Screens send events to BLoCs or call Cubit methods,
then rebuild from the state they emit. Repositories turn HTML, JSON and stored
records into shared [item models](../lib/models/item/).

```mermaid
flowchart LR
    ui["HackiApp<br/>GoRouter<br/>Screens"] -->|Events| state["BLoCs<br/>and Cubits"]
    state -->|State| ui
    state --> native["Platform services"] --> os["iOS and Android<br/>Translation, lifecycle"]
    state --> local["Local repositories"] --> stores[("Hive, Sembast,<br/>preferences and<br/>secure storage")]
    state --> api["HackerNewsRepository"] --> fb["HN Firebase API"]
    state --> web["HackerNewsWebRepository"]
    web -.-> go["Optional Go service<br/>Anonymous retries<br/>SQLite cache"]
    web -->|HTML| hn["HN website"]
    state --> auth["AuthRepository<br/>PostRepository"] -->|Forms| hn
    state --> search["SearchRepository"] --> algolia["Algolia"]
    classDef device fill:#eaf8f4,stroke:#408c80,color:#152c42
    classDef remote fill:#fff4e9,stroke:#cd773d,color:#152c42
    class os,stores device
    class fb,hn,go,algolia remote
```

<details>
<summary>View the static diagram without Mermaid</summary>

![Hacki startup, state management, storage and remote services](architecture.svg)

</details>

[Startup and navigation](#startup-and-navigation) ·
[Feeds](#loading-a-feed) · [Threads and search](#threads-and-search) ·
[Signed-in actions](#signed-in-actions) · [Storage](#storage-and-offline-reading) ·
[Native integrations](#native-integrations)

## Startup and navigation

1. [`main()`](../lib/main.dart) initializes Flutter, Hive and Hydrated Bloc.
   [`setUpLocator()`](../lib/config/locator.dart) registers shared dependencies
   with GetIt. It awaits [NetworkProxyService](../lib/services/network_proxy_service.dart)
   before constructing network repositories so the saved proxy applies to the
   first requests. [WebViews](../lib/services/web_view_proxy.dart) have their
   own proxy configuration where supported.
2. The app loads the language and tab order before `runApp`. `HackiApp` uses
   `MultiBlocProvider` for shared state, including preferences, feeds and
   authentication. [PreferenceCubit](../lib/cubits/preference/preference_cubit.dart)
   drives theme and locale changes above `MaterialApp.router`.
3. [GoRouter](../lib/config/router.dart) opens [HomeScreen](../lib/screens/home/home_screen.dart)
   and handles routes such as `/item?id=123`. If the caller supplies only an
   ID, the router fetches the item through `HackerNewsRepository`. For an
   existing item, [goToItemScreen](../lib/extensions/item_action_mixin.dart)
   pushes the item route or updates [SplitViewCubit](../lib/cubits/split_view/split_view_cubit.dart)
   to show the item beside the list.
4. [ItemScreen](../lib/screens/item/item_screen.dart) creates a fresh
   `CommentsCubit` and `TranslationCubit` for each thread in either layout.
   `CommentsCubit` uses the app's preferences, filters and blocklist and
   coordinates translation through `TranslationCubit`. The submit route
   provides its own [SubmitCubit](../lib/cubits/submit/submit_cubit.dart).

## Loading a feed

[StoriesBloc](../lib/blocs/stories/stories_bloc.dart) waits for preferences
before loading the enabled story tabs. Each tab has its own page, loading
status and stream subscription. Reordering tabs preserves loaded pages.
[StoriesListView](../lib/screens/widgets/stories_list_view.dart) watches the
state for its feed and the read status of its stories.

```mermaid
flowchart TD
    load["StoriesBloc<br/>Load a page"] -->|Offline| local["OfflineRepository<br/>Read saved stories"]
    load -->|Web| web["HackerNewsWebRepository<br/>Parse HTML and More link"]
    load -->|API or eligible retry| api["HackerNewsRepository<br/>Load stories by ID"]
    local --> story["StoryLoaded"]
    web --> story
    api --> story
    story --> state["StoriesBloc<br/>Apply filters and read status"]
    state -->|StoriesState| view["StoriesListView<br/>Rebuild the affected feed"]
```

- **Web** is the default. [HackerNewsWebRepository](../lib/repositories/hacker_news_web_repository.dart)
  uses Dio and parses HN pages. [RemoteConfigCubit](../lib/cubits/remote_config/remote_config_cubit.dart)
  supplies selectors for story rows. Its [repository](../lib/repositories/remote_config_repository.dart)
  reads [JSON from GitHub](../assets/remote-config.json) in release builds
  and [bundled JSON](../assets/remote-config-dev.json) in other builds.
- **API** uses [HackerNewsRepository](../lib/repositories/hacker_news_repository.dart)
  and [FirebaseClient](../lib/services/firebase_client.dart) to read the
  [HN Firebase API](https://github.com/HackerNews/API). [StoryType](../lib/models/story_type.dart)
  determines which lists have an API endpoint. A web-only feed such as Pool
  still needs HTML for its list, even though Firebase can return each item.
- **Offline** uses the [downloaded snapshot](#storage-and-offline-reading).
  Comment lists spanning multiple stories, such as Best Comments, have a
  separate [HnListCubit](../lib/cubits/hn_list/hn_list_cubit.dart).
  [HnListView](../lib/screens/home/widgets/hn_list_view.dart) shows an offline
  banner because those lists only exist on the website.

### Two ways a web read can recover

| Where | Trigger | What happens |
| --- | --- | --- |
| [Dio adapter](../lib/utils/dio/adapters/hacker_news_fallback_adapter.dart) | HN returns 403, 429 or 503 for an eligible anonymous read and the [build configuration](../lib/config/app_environment.dart) includes a backend URL and key | The adapter retries through the [Go service](../server/README.md). The same parser consumes the HTML. If the retry fails, the adapter returns the original response. |
| [StoriesBloc](../lib/blocs/stories/stories_bloc.dart) | A web page reports a rate-limit or parsing error and the feed has a Firebase endpoint | The bloc retries the same page using the API. Later pages use the fetched IDs until refresh. |

The [Go handler](../server/internal/proxy/proxy.go) accepts only allowlisted
public HN pages. It treats cached GET responses in SQLite as fresh for 30
minutes and can serve stale HTML if HN rate limits a refresh.
The adapter only retries bodyless `GET` or `HEAD` requests without
`Cookie` or `Authorization` headers. Firebase, Algolia and account actions
bypass this service.

## Threads and search

[CommentsCubit](../lib/cubits/comments/comments_cubit.dart) chooses how to
load a discussion independently of the feed source. Online, it first tries
to refresh the root item from Firebase to get the current child IDs.

| Thread mode | How comments arrive |
| --- | --- |
| Lazy | Fetch direct children by ID. Expanding a branch loads the next level. |
| Eager, natural order | Parse the HN thread when web fetching is allowed and the cache does not take priority. On a web stream error, retry recursively through Firebase. |
| Eager, newest or oldest first | Sort the child IDs and fetch comments recursively through Firebase. |
| Offline | Keep the supplied root item and read downloaded comments from Hive. |

When a revisited story has the same descendant count, the Cubit can reuse
[comments in memory](../lib/services/caches/comment_cache.dart). It can also
use a saved session for a web thread when Show Dead Comments is enabled.
Pages requested with a cookie bypass the [shared HTML cache](../lib/utils/dio/interceptors/cache_interceptor.dart).

In-thread search matches loaded comments, including the displayed translations.
For an HN-wide search, [SearchCubit](../lib/cubits/search/search_cubit.dart) sends
the query and filters to [SearchRepository](../lib/repositories/search_repository.dart),
which maps [Algolia](https://hn.algolia.com/api) hits to stories and comments.
Opening a result loads the thread from HN because the search hit lacks child IDs.

## Signed-in actions

[AuthBloc](../lib/blocs/auth/auth_bloc.dart) tracks the active account and
profile. [AuthRepository](../lib/repositories/auth_repository.dart) reuses
the saved session and handles actions such as voting, flagging and favoriting.
[PostRepository](../lib/repositories/post_repository.dart) uses that session
for replies, edits and submissions. A successful reply follows this path.

```mermaid
sequenceDiagram
    participant UI as Thread UI
    participant C as PostCubit
    participant P as PostRepository
    participant A as AuthRepository
    participant H as HN website
    UI->>C: Post a reply
    C->>P: comment(parentId, text)
    P->>A: Request session
    A-->>P: Session cookie
    P->>H: GET parent page with cookie
    H-->>P: Reply form and token
    P->>A: Recheck saved session
    A-->>P: Same cookie
    P->>H: POST comment with token
    H-->>P: Redirect to parent
    P-->>C: Success
    C-->>UI: Emit successful PostState
    UI->>UI: Show pending reply
```

[PostableRepository](../lib/repositories/postable_repository.dart) can repeat
the form **read** once after renewing an expired session. It never automatically
replays a submitted action, which could duplicate a reply. A CAPTCHA can require
[web login](../lib/screens/hn_login/hn_login_screen.dart). The
[thread listener](../lib/screens/item/item_screen.dart) adds a pending reply
through `CommentsCubit` only after [PostCubit](../lib/cubits/post/post_cubit.dart)
reports success. A thread refresh replaces this placeholder with HN data.

## Storage and offline reading

`StoriesBloc` gathers IDs for enabled story feeds, using HTML for web-only
lists and Firebase for the others. It fetches stories with discussions and
their comments through Firebase. If requested, [OfflineRepository](../lib/repositories/offline_repository.dart)
also downloads the linked article's HTML. Entering offline mode reloads the
feeds from this snapshot. Hacki also enters this mode if it detects no
connection at startup.

| Store | What uses it |
| --- | --- |
| Memory | [CommentCache and DraftCache](../lib/services/caches/) hold comments and reply drafts. Dio caches eligible HN pages by URL. |
| Hive | Offline downloads, [reading history](../lib/repositories/history_repository.dart), [collapsed comments](../lib/repositories/collapse_state_cache_repository.dart) and [translations](../lib/repositories/translation_cache_repository.dart) use separate boxes. |
| Hydrated Bloc | Restores selected Cubit state, including [hidden items](../lib/cubits/hide/hide_cubit.dart) and remote configuration. Like Hive, its storage lives in the temporary directory and the OS may clear it. |
| [Sembast](../lib/repositories/sembast_repository.dart) | Stores reply history, child IDs and cached items in `hacki.db`. Link metadata goes in `hacki_cache.db`. |
| [Preferences](../lib/repositories/preference_repository.dart) | Shared preferences hold settings and unread IDs. Favorites and pins use [synced preferences](../components/synced_shared_preferences/) on iOS. |
| FlutterSecureStorage | The preference repository stores the username, session cookie and any password saved by native login here. |

## Native integrations

- **Story widgets** fetch their own stories and keep snapshots outside the
  Flutter widget tree. The [iOS](../ios/StoryWidget/StoryRepository.swift) and
  [Android](../android/app/src/main/kotlin/com/jiaqifeng/hacki/widget/StoryRepository.kt)
  repositories obtain feed IDs from Firebase or HN HTML, then load stories
  from Firebase. [StoryWidgetService](../lib/services/story_widget_service.dart)
  sends theme colors over `hacki/story_widget`. Tapping a story opens an item
  link in Hacki.
- **Translation** runs on the device. [TranslationCubit](../lib/cubits/translation/translation_cubit.dart)
  calls [NativeTranslationService](../lib/services/native_translation_service.dart),
  which checks memory and Hive before sending uncached text over
  `hacki/translation` to [Apple Translation](../ios/Runner/NativeTranslationBridge.swift)
  or [Android ML Kit](../android/app/src/main/kotlin/com/jiaqifeng/hacki/CommentTranslationHandler.kt)
  when available. The original comment remains available.
- **Reply notifications** use polling. When enabled for a signed-in user,
  [NotificationCubit](../lib/cubits/notification/notification_cubit.dart)
  checks up to 15 recent submissions every five minutes and compares their
  child IDs with Sembast. On iOS, Workmanager can also run
  [Fetcher](../lib/services/fetcher.dart) in a separate isolate. It restores the
  proxy, creates its own repositories and can post a local notification.
  [HomeScreen](../lib/screens/home/home_screen.dart) handles notification taps
  by marking the reply read and opening its parent story. It also resolves
  incoming shared HN links.
