# How it works

Details of what OptTab does, and why. [README](../README.md) has the keys, the permission steps and what
OptTab reads.

## Order of the windows

The order is fixed when the switch starts, with the current window first, then the other windows on this
Space, then those in full screen or on another Space, then the minimised ones. Each group keeps the
order that macOS gives. So a quick tap leaves the Space only if it has no other window, and restores a
minimised window only if no other window is open.

## The panel

In the panel, a bold title and a dot in the accent colour mark the current window and stay there while
the selection moves. Two arrows mark full screen windows, except the current one, which keeps the dot,
and a Dock icon marks minimised windows. A long list scrolls to keep the selection in view.

### Titles

The rows leave out what would only repeat, because the app's name is already at the top:

- The app's name at the end of a title, with its version: `Notes - Obsidian 1.16.2` becomes `Notes`. It must
  be the exact name, after a hyphen or dash with spaces around it.
- The app's name and an em dash at the start: `cmux — opt-tab` becomes `opt-tab`.
- In Chrome and Edge, a profile after the browser's name, if all windows have the same one. Otherwise it stays,
  to tell them apart: `Page – Anna`. A window that has the browser's name but no profile counts as different.
  One without the browser's name does not count, because its profile is unknown. This is usual for a window that
  OptTab knows only from the [Window menu](#windows-on-other-spaces).
- In Safari, a profile at the start, such as `Personal — `, if at least two titles could be read and all of them
  have the same one. With a single title it could be a part of the page's name.

A title that would have nothing left stays as it is.

In Chrome and Edge, a hat with glasses before the title marks a private window, instead of the browser's
words `(Incognito)`, `(InPrivate)` or `（シークレット モード）`, which VoiceOver still reads. Any other mark, such
as `(Guest)` or the words in another language, stays as text after the title.

A private window that OptTab knows only from the [Window menu](#windows-on-other-spaces) has no hat, because
its title there usually lacks the browser's name and words. So a row without a hat can still be a private window.
And a page there with a name of exactly the form `Page - Google Chrome (Incognito)` gets a hat although its
window need not be private.

A title that is too long for its row is cut at its end. A mark or profile after it stays whole, unless it
is longer than the row by itself. So long titles that start alike can look the same, and a project's name at
the end can be out of sight.

### Folders in Finder

Finder's titles are only the names of the folders. So in Finder each row also has, in small grey text after the
title, the folder that contains it, with `~` for your home folder and `/` at the end:
`Plan  ~/Documents/2026/`. It appears a moment after the panel, because reading it takes Finder a few
milliseconds for each window, sometimes more. If there is not enough room, the start of the path is cut, and beside a very long title there is no path.

OptTab reads it once for each switch, from the path bar at the bottom of the Finder window. A row has only its
title if:

- The path bar is hidden. Choose View > Show Path Bar in Finder.
- The window shows no folder, such as search results or Recents, or the top of a disk. But if you select an item
  there, and the window is called like a folder that the item is in, that folder's place is shown. For
  example, a tag and a folder can both be called Work.
- The path bar has the title twice in a row: a folder in one of the same name, or a selected item with the name
  of its folder. The two look the same there.
- OptTab knows the window only from the [Window menu](#windows-on-other-spaces).
- Finder did not answer in time. The rows after that one then have none either.

A list view can have open subfolders. If you select an item deep in one that has the name of the window's own
folder, the path of that item is shown.

### Pointer

The pointer selects a row only after it has moved a few points, so the row that happens to be under it
when the panel opens or the list scrolls is not selected. The last input wins: ⇥ and the arrow keys move
on from the row that the pointer selected, and the pointer must move a few points again before it
selects another. Moving it off the rows keeps the selection.

### One window

With one window, the panel shows that window. Releasing ⌥, or a click, then changes nothing if you are
already on it, and a quick tap does nothing. If you are in a dialog of the app that is not listed, they
bring the window forward. If the only window is minimised or on another Space, a quick tap goes to it
too.

### No window

If the app has no window to list, the panel says No open windows. It opens at once, also after a quick
tap, stays for at least a second, and then closes as soon as ⌥ is up. Esc, with or without ⌥, or going to
another app closes it earlier. Pressing ⌥⇥ again while it shows changes nothing. It also says this when
all windows are minimised and Include Minimised Windows is off, when only dialogs are open, and when it
cannot find the app's windows on [other Spaces](#windows-on-other-spaces).

If something could not be read, for example because the app did not answer or its menus took too long,
OptTab cannot know that there is no window. Then no panel opens.

### When OptTab is in front

If OptTab itself is in front, for example just after you opened it, the first ⌥⇥ only brings back the
app you came from, without the panel. This is the same with one window or none, and with a quick tap.

### Gear and hidden icon

Clicking the gear cancels the switch and closes the panel, and you can then release ⌥.

Opening OptTab again while it is running turns Show Icon in Menu Bar on again. The gear also leads to
the setting, but only where the panel opens: not in an app that does not answer, for example, and not if
the hotkeys could not be registered. The icon stays hidden when OptTab starts, so if it was not
running, open it twice.

## Windows on other Spaces

macOS lists only an app's windows on the current Space. OptTab finds the others in two ways: it
remembers the windows that it listed since it started, and it reads the app's Window menu. So:

- An app without the usual Window menu shows a window of another Space only after you pressed ⌥⇥ once
  while that window was in sight, or if it is the window you last used in that app.
- A window that is known only from the menu has no full screen mark until you have been on it and
  pressed ⌥⇥ there. A dialog on another Space can be listed as if it were a window.
- The menu has only titles, and some apps shorten or change them there. OptTab compares the titles and
  the menu's marks so that no window is listed twice. If several windows have the same title, or titles
  that do not resemble those in the menu, a window of another Space can be missing, or the wrong one can
  be chosen.
- A window with tabs is one row, for the tab in front. But the tabs of a window on another Space can
  each have a row until OptTab has listed that window once.
- If finding the windows in the menu takes more than 0.3 seconds, OptTab stops asking and this switch
  goes without them. An answer that is still on its way can add its own time.
- If a window known only from the menu closes or changes its title before the switch, choosing it does
  nothing. Press ⌥⇥ again.

## Dialogs

Each switch reads the windows of the front app only, or of the app you came from if OptTab itself is in
front. Dialogs and utility panels are left out, except a dialog that is minimised: AppKit windows report
themselves as dialogs (`AXDialog`) while minimised (seen on macOS 27.3), so the two cannot be told
apart.

A window or a menu item that belongs to another process than the app's is left out too, so that an app cannot
make OptTab bring another app's window to the front. No app has been seen returning one.

## Apps that do not answer

If an app does not answer, the request gives up after 1 second and OptTab stops reading: the switch does
nothing, or lists only the windows of this Space, or the panel shows the remaining windows without
titles. An app that answers slowly can still hold OptTab up for longer, because each request has its own
limit.

A switch to a window usually goes on after a time-out, so the window can still come to the front later, once the
app answers again. The next switch in the same app waits until the requests of the last one are over, usually
for up to about 3 seconds. A switch in another app does not wait for them.

## The guide

The guide has two slides about using OptTab and one about the permission. It stays above other windows
until you choose Open System Settings, so that it does not cover the settings. OptTab does nothing
without the permission, so until then the guide has Quit OptTab instead of a Close button.

Once you allow OptTab, the guide notices it within about a second, says that OptTab is ready, and closes
by itself about 2 seconds later. If you allowed only some apps and not the one in front when the guide
opened, the guide names that app instead; add it, or choose Close. Pressing ⌥⇥ in another app that is
not allowed also opens the guide with its name.

### Opening the guide again

Choose OptTab Guide… in the menu. If the app in front is allowed, this shows only the two slides about
using OptTab; if only others are, it names the app. Closing the guide then leaves OptTab running.
Pressing ⌥⇥ in an app without access also opens the guide. Opening OptTab, or opening it again from
Finder or Spotlight, shows the guide only while OptTab has no access to any app. Opening it again also
brings back a hidden menu bar icon.

## The permission from macOS 27.3

- An app without a bundle identifier cannot be added on its own. It needs access to all apps, and the
  guide says so.
- An app can refuse OptTab even though macOS reports access (`AXUIElement.h` calls the report advisory).
  The guide then says that the app refused, until OptTab can read that app's windows again: press ⌥⇥ in
  the app to retry. Removing the access also ends it, if the guide is open for that app at the time. No
  app has been seen doing this yet.
- Unconfirmed: third-party reports say that access to one app may first last only 24 hours, and can be
  changed in the settings.

Why OptTab does not simply ask: macOS 27.3 has a way for an app to ask about a single app
(`kAXTrustedCheckOptionTargetBundleIdentifier` in `AXUIElement.h`). OptTab tried it, and macOS showed
nothing. The log of `universalAccessAuthWarn` said `phase=notEntitled`, sometimes followed by
`phase=recentlyDenied via=bundle`. So the question seems to be kept for apps with an entitlement that
OptTab does not have. OptTab still sends the request, because it seems to be what lists the app under
Recently Requested, for a short while according to third-party reports.
