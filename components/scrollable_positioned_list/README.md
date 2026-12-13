# scrollable_positioned_list

A copy of [scrollable_positioned_list](https://pub.dev/packages/scrollable_positioned_list)
0.3.8 with one change in `lib/src/positioned_list.dart`.

The leading and trailing slivers report each item's new child index through
`findChildIndexCallback` when the positioned index changes. Without it, a
`jumpTo` that re-centres the list on another item keeps the slivers' children
together with the layout offsets cached for the items they held before, and the
list can end up showing items far from the requested one.

Return to the published package once it includes this fix.
