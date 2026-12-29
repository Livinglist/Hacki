/// The choice returned to the caller when the item sheet closes.
enum MenuAction {
  upvote,
  downvote,
  fav,
  share,
  block,
  flag,

  /// Support restoring a dead item.
  vouch,

  /// Withdraw the current account's vouch, even after the item is restored.
  unvouch,
  cancel,
}
