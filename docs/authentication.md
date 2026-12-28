# Hacker News sign-in and sessions

Hacki can show your saved account while offline. Seeing your username tells
you which account is selected. Hacker News still needs to accept the session
cookie before you can vote, reply or change a favorite.

## What happens after an upgrade?

| What Hacki has saved | Opening a thread with Show Dead Comments enabled | Voting or replying |
| --- | --- | --- |
| No account | Loads the public page. | Sign in first. |
| Username and a valid session | Uses the session for web requests. | Uses the same session. |
| Username and an old password, without a session | Loads the public page. | Tries the saved password to obtain a session. If successful, the action continues. |
| Username only | Loads the public page. | Offers to sign in again as that user. |

If Hacker News rejects a saved session, Hacki discards that cookie. A thread
can still display public comments. An explicit action can bring up the login
dialog. After signing in again, check the thread before retrying. Hacki
doesn't automatically replay the failed action, which avoids duplicate replies.

### Does Hacki log in every five minutes?

No. The five-minute delay limits how often an action can try a password
saved by an older version. Concurrent actions share one attempt. The delay
is kept in memory, so restarting Hacki resets it. Neither restarting nor
waiting five minutes starts a login. A saved session survives restarts.

An automatic login with an old password saves the cookie and keeps the old
password in secure storage. A successful manual login through either form
replaces the old password with the session. Logging out of Hacki clears the
local username, password and session.

### Why do some comments still say `[dead]`?

Only the signed-in Hacker News website can supply the text of a dead
comment. The public API can return just the placeholder. Follow the
[Show Dead Comments settings](../README.md#show-dead-comments) and check
that you're using the same Hacker News account in both places. Offline
copies and threads loaded through the API after a rate limit can still
show the placeholder.

## Choosing a session in code

- [AuthBloc](../lib/blocs/auth/auth_bloc.dart) restores the local account at
  startup. `AuthLoadProfile` requests public profile data. A connectivity
  change or app resume can retry that lookup without sending credentials.
- [HnLoginScreen](../lib/screens/item/widgets/hn_login_screen.dart) opens the
  Hacker News form for [interactive login](../README.md#logging-in-with-a-captcha).
  It clears the shared web view's Hacker News `user` cookie before and after
  the flow. `onWebLogin` checks the account Hacker News identifies before
  accepting the session. Cancelling closes the web form without signing in.
- For optional reads, use [AuthRepository](../lib/repositories/auth_repository.dart)
  and call `savedSessionCookie()`. If it returns null, fetch anonymously.
  Report a rejected cookie with `invalidateSession(cookie, prompt: false)`.
- For an explicit action, call `sessionCookie()`. If it returns null, stop
  the action. The UI listens to `loginRequired` for accounts that need an
  interactive login. Use the same session for the item link or form and the
  request that acts on it, as in [PostRepository](../lib/repositories/post_repository.dart).

Keep passwords, session cookies, form tokens and action URLs out of logs and
bug reports. To diagnose repeated logins, record the request method, path
without query parameters, and response status.
