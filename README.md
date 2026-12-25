# OptTab

A small macOS menu bar app that switches between the windows of the current app, including
full screen windows, windows on other Spaces and windows minimised to the Dock. The keys work like Cmd+Tab, but the panel is a list of window titles
under the app's name. It follows the system light or dark mode. The text is in English or Japanese,
following the system language, with English for any other language.

| Key | Action |
| --- | --- |
| Hold ⌥, press ⇥ | Show the windows; ⇥ again moves forward |
| ⌥⇧⇥ | Move backward |
| ↑ ↓, or ← → | Move the selection: ↑ and ← backward, ↓ and → forward |
| Move the pointer onto a row | Select that window |
| Release ⌥, or click | Switch to the window, restoring it if minimised |
| Esc | Cancel |

A quick ⌥⇥ tap switches without showing the panel. The order is fixed when the switch starts,
with the current window first, then the other windows on this Space, then those in full screen or on
another Space, then the minimised ones. Each group keeps the order that macOS gives. So a quick tap leaves
the Space only if it has no other window, and restores a minimised window only if no other window is open.

In the panel, a bold title and a dot in the accent colour mark the current window and stay there while
the selection moves. Two arrows mark full screen windows, except the current one, which keeps the dot, and
a Dock icon marks minimised windows. A title that is too long for its row is
shortened in the middle. A long list scrolls to keep the selection in view.

The pointer selects a row only after it has moved a few points, so the row that happens to be under it
when the panel opens or the list scrolls is not selected. The last input wins: ⇥ and the arrow keys move
on from the row that the pointer selected, and the pointer must move a few points again before it selects
another. Moving it off the rows keeps the selection.

With one window, the panel shows that window. Releasing ⌥, or a click, then changes nothing if you are
already on it, and a quick tap does nothing. If you are in a dialog of the app that is not listed, they
bring the window forward. If the only window is minimised or on another Space, a quick tap goes to it too.

If OptTab itself is in front, for example just after you opened it, the first ⌥⇥ only brings back the app
you came from, without the panel. This is the same with one window and with a quick tap.

## Menu and settings

The menu bar icon opens the menu. The gear at the top right of the panel opens the same menu: click it
while you hold ⌥. That cancels the switch and closes the panel, and you can then release ⌥. The menu has:

- Include Minimised Windows: whether the panel lists them.
- Show Icon in Menu Bar: turn it off to hide the icon. OptTab keeps running.
- Launch at Login.
- OptTab Guide… (and the state of the permission before macOS 27.3), and Quit OptTab.

To bring a hidden icon back, open OptTab again from Finder or Spotlight while it is running. This turns
the setting on again. The gear also leads to the setting, but only where the panel opens: not in an app
without a window to list, for example, and not if the hotkeys could not be registered. The icon stays
hidden when OptTab starts, so if it was not running, open it twice.

## Build

Needs the Xcode Command Line Tools with the macOS 27.3 SDK or later; Xcode is not required. An
older SDK fails to compile. The built app still targets macOS 14 or later.

    scripts/build-app.sh          # creates build/OptTab.app
    swift test                    # unit tests
    swift run LiveTest            # drives the core against its own small test windows

`LiveTest` needs the Accessibility permission for the terminal it runs in. It is a developer tool
and is not part of the app. It also has:

    swift run LiveTest --full-screen                  # switch to and from a full screen test window
    swift run LiveTest --render <folder> Resources    # draw the panel and guide with made-up titles
    swift run LiveTest --strings build/OptTab.app     # check the languages and icon in a built app

The full screen test takes over the screen for about 20 seconds.

Rendering also checks that the panel follows a light or dark mode change and looks different in the
two modes, that VoiceOver gets the panel's texts in both languages, that the guide's headline, message
and main button are translated, that no text of the guide is cut off or covered, and that its text and
main button stay in place from slide to slide. It fails if an image cannot be drawn. Glass is drawn as
a flat fill in these images, so they do not show how translucent the panel is on screen.

The linker may warn about missing search paths under `/Library/Developer/CommandLineTools/Developer`.
This package does not set those paths.

## Permission

Move `build/OptTab.app` to `/Applications` and open it. A short guide opens: two slides about using
OptTab and one about the permission. It has no title bar; drag it anywhere to move it. It stays above
other windows until you choose Open System Settings, so that it does not cover the settings. OptTab
does nothing without the permission, so until then the guide has Quit OptTab instead of a Close button.
It needs no Screen Recording or Input Monitoring permission.

### macOS 27.3 and later

The permission is in Privacy & Security > System & App Protection Override. The last slide leads there:

1. Choose Open System Settings on the slide.
2. Press + and choose OptTab: under Recently Requested, or with Choose App… from Applications.
3. Choose Override System Protections to allow all apps, or Choose Apps to allow only some. The
   second gives OptTab less access. Then confirm the warnings. They are expected, because this
   permission is powerful.

The guide notices the change within about a second, says that OptTab is ready, and closes by itself
about 2 seconds later. If you allowed only some apps and not the one in front when the guide opened,
the guide names that app instead; add it, or choose Close. Pressing ⌥⇥ in another app that is not
allowed also opens the guide with its name.

- An app without a bundle identifier cannot be added on its own. It needs access to all apps, and the
  guide says so.
- An app can refuse OptTab even though macOS reports access (`AXUIElement.h` calls the report
  advisory). The guide then says that the app refused, until OptTab can read that app's windows
  again: press ⌥⇥ in the app to retry. Removing the access also ends it, if the guide is open for that
  app at the time. No app has been seen doing this yet.
- Unconfirmed: third-party reports say that access to one app may first last only 24 hours, and can
  be changed in the settings.

Why OptTab does not simply ask: macOS 27.3 has a way for an app to ask about a single app
(`kAXTrustedCheckOptionTargetBundleIdentifier` in `AXUIElement.h`). OptTab tried it, and macOS showed
nothing. The log of `universalAccessAuthWarn` said `phase=notEntitled`, sometimes followed by
`phase=recentlyDenied via=bundle`. So the question seems to be kept for apps with an entitlement that
OptTab does not have. OptTab still sends the request, because it seems to be what lists the app under
Recently Requested, for a short while according to third-party reports.

### Before macOS 27.3

The permission covers all apps. Choose Open System Settings on the last slide and turn on OptTab under
Privacy & Security > Accessibility. The guide notices this in the same way.

### Opening the guide again

Choose OptTab Guide… in the menu. If the app in front is allowed, this shows only the two slides about
using OptTab; if only others are, it names the app. Closing the guide then leaves OptTab running.
Pressing ⌥⇥ in an app without access also opens the guide. Opening OptTab, or opening it again from
Finder or Spotlight, shows the guide only while OptTab has no access to any app. Opening it again also
brings back a hidden menu bar icon.

### Rebuilding

The default signature is ad hoc. macOS then usually ties the permission to that exact build, so
expect to grant it again after each rebuild: remove the old entry from the list first. A
self-signed certificate should avoid this (not tested here):

1. In Keychain Access, choose Certificate Assistant > Create a Certificate.
2. Enter a name, for example `OptTab Local`; Identity Type: Self-Signed Root; Certificate Type:
   Code Signing.
3. Build with `CODESIGN_IDENTITY="OptTab Local" scripts/build-app.sh`.

## Conflicts

- A Karabiner-Elements rule for Option+Tab must be disabled, or OptTab never sees the key.
- Other switchers that use Option+Tab, such as AltTab, must be quit.
- If Karabiner maps `right_option` to `fn`, as on the author's Mac, only the left Option key works.

## Limits

- macOS lists only an app's windows on the current Space. OptTab finds the others in two ways: it remembers
  the windows that it listed since it started, and it reads the app's Window menu. So:
  - An app without the usual Window menu shows a window of another Space only after you pressed ⌥⇥ once
    while that window was in sight, or if it is the window you last used in that app.
  - A window that is known only from the menu has no full screen mark until you have been on it and pressed
    ⌥⇥ there. A dialog on another Space can be listed as if it were a window.
  - The menu has only titles, and some apps shorten or change them there. OptTab compares the titles and
    the menu's marks so that no window is listed twice. If several windows have the same title, or
    titles that do not resemble those in the menu, a window of another Space can be missing, or the
    wrong one can be chosen.
  - A window with tabs is one row, for the tab in front. But the tabs of a window on another Space can
    each have a row until OptTab has listed that window once.
  - If finding the windows in the menu takes more than 0.3 seconds, OptTab stops asking and this switch goes
    without them. An answer that is still on its way can add its own time.
  - If a window known only from the menu closes or changes its title before the switch, choosing it does
    nothing. Press ⌥⇥ again.
- Each switch reads the windows of the front app only, or of the app you came from if OptTab itself is in
  front. Dialogs and utility panels are left
  out, except a dialog that is minimised: AppKit windows report themselves as dialogs
  (`AXDialog`) while minimised (seen on macOS 27.3), so the two cannot be told apart.
- If an app does not answer, the request gives up after 1 second and OptTab stops reading: the
  switch does nothing, or lists only the windows of this Space, or the panel shows the remaining windows
  without titles. An app that answers
  slowly can still hold OptTab up for longer, because each request has its own limit.

## Security

- Accessibility access is powerful: an app that has it can read the contents of the apps it covers
  and control them. macOS does not narrow it to what OptTab does. From macOS 27.3 you can limit it to
  chosen apps. Access to all apps, the only choice before 27.3, also lets an app see what is on
  screen and what you type.
- OptTab uses it to read, when you press ⌥⇥, the front app's window list (if OptTab itself is in front, that
  of the app you came from), and each window's type, title, minimised, full
  screen and main state, which one is focused, and the titles of its tabs; and to restore, make main and
  raise the window you choose.
- It also reads the same app's menus, from the right, until it finds the one that lists the windows. Of each
  menu item it reads only what kind of command it is, and the title and mark of those that stand for a
  window. It presses such an item only if you choose a window that nothing else leads to. Just before,
  it checks again that the item stands for a window and has the same title, and otherwise does nothing. macOS
  has no way to check and press in one step, so a menu that changes in that instant could still get in between.
- Titles are read when a switch starts and when the panel opens, and once more in the menu when you choose a
  window that is known only from there. They are dropped when the panel has closed and the switch to the
  chosen window is done. They are not logged, stored or sent. Between switches, OptTab keeps only references to
  the windows it has listed, in memory, until they close or OptTab quits. The app stores two settings: whether to include minimised windows, and whether to show the
  menu bar icon. macOS also remembers for the app whether that icon is visible.
- Hotkeys are registered with the system, which reports only those combinations. Esc and the four
  arrow keys are registered only during a switch, and the Option key state is read only during a
  switch. There is no event tap and no keyboard monitoring.
- The pointer's position is read once when the panel opens. After that, macOS reports its movement to
  the panel only while it is over the panel. The mouse is not monitored elsewhere.
- There is no network code, third-party code, shell execution or AppleScript.

Check it yourself:

    otool -L build/OptTab.app/Contents/MacOS/OptTab       # linked frameworks
    codesign -d --entitlements - build/OptTab.app         # prints no entitlements
    codesign -dv build/OptTab.app 2>&1 | grep flags       # includes "runtime"
    grep -rnE 'URLSession|NWConnection|CFSocket|import Network|http|Process\(|NSAppleScript|CGEvent\.tap|GlobalMonitor' Sources

The last command should print nothing. The app is not sandboxed, and it is not notarised.

## Manual tests

Automated tests cover the selection logic, including one window and the pointer, which windows of other
Spaces are listed, with a stand-in app, the panel's rows,
header, gear, scrolling and size, the menu item for the icon, what opening OptTab again does, and
restoring and raising the test app's windows. They do not cover the keys, the mouse and the system
settings below. Items 1 to 4 and the long list in 5 were checked once with test windows on macOS 27.3,
in dark mode, but only the arrows went through the whole list, not ⇥. The rest has not been tested
yet. Repeat 1 to 5 for Chrome, Finder and VS Code:

1. Open 3 or more windows. Hold ⌥ and press ⇥ repeatedly: every window is reached, and it wraps.
   Repeat with ⇧, with ↑ and ↓, and with ← and →. No window changes until ⌥ is released.
2. Tap ⌥⇥ quickly: it switches to another window and the panel does not flash. Type: the text goes
   to the new window.
3. Minimise two windows and select one: only that one is restored, and typing goes to it.
4. Press Esc, and separately click a row.
5. With more windows than fit in the list, move past both ends: the selected row stays in view.
   With one minimised window and no other, tap ⌥⇥ quickly: it is restored. Minimise it again and hold ⌥:
   the panel shows it, and releasing ⌥ restores it.
6. Open the panel over a full screen app and on a second display. Then, in Chrome, Finder and VS Code, put
   one window in full screen and leave two on the desktop. Start OptTab, and press ⌥⇥ on the desktop: all
   three are listed, none twice. The full screen one can lack its arrows. Select it with the panel: the
   Space changes, and typing goes there. Press ⌥⇥ there, and go back to a desktop window in the same way.
   Hold ⌥ and press ⇥ again: the full screen one now has the arrows, and VoiceOver reads it as full screen.
   Close one of the desktop windows: a quick tap now goes to the full screen window, and another one back.
   Repeat with a window on another desktop instead of full screen.
7. Quit the app, or close a window, while the panel is open: the panel goes away or the switch does
   nothing.
8. Switch between light and dark mode while OptTab runs: the panel follows.
9. Open OptTab without any access: the guide appears at the side of the screen, above other windows, and
   System Settings does not open by itself. Go through the slides and back. Drag the guide by its
   background. Hold ⌥ and press ⇥: OptTab stays in the background. Choose Open System Settings: the
   settings can now cover the guide. Follow the steps: OptTab can be added, the guide returns to the
   top, says that OptTab is ready, and closes after about 2 seconds.
   Check that the drawn steps match the real settings, and whether the button that allows OptTab
   stays disabled until everything is set to OK.
   Allow only some apps, then press ⌥⇥ in another one: the guide names that app, and Close leaves
   OptTab running. Open it again and add the app: the guide says ready and closes.
   Remove the access: ⌥⇥ opens the guide again. Quit OptTab on each slide quits without a question.
   With access, open OptTab again from Finder: no guide appears. Choose OptTab Guide… in the menu: two
   slides, which stay open until you close them, with a button or Esc.
   Click the guide, then switch with ⌥⇥: the panel is above the guide, and typing goes to the chosen
   window, not to the guide.
10. Turn on Reduce Motion, Reduce Transparency and Increase Contrast in turn, and check the panel and
    the guide.
11. Use every page of the guide with the keyboard only (⇥, Space, Return, Esc), with Keyboard
    Navigation off in System Settings, and with VoiceOver: it reads each new page, and that OptTab is
    ready.
12. Turn on Launch at Login, then log out and in.
13. With access and two or more Finder windows open, open OptTab again from Finder. Press ⌥⇥, then
    type: the text goes to the chosen Finder window. If OptTab was still in front, the first press only
    brings Finder back, and the second one switches. Repeat with ⌥⇧⇥. Repeat with one Finder window and a
    quick tap: if OptTab was in front, Finder comes back and no panel shows. Then select a folder in a
    list view and press ⌥→: Finder opens it with its subfolders, so OptTab no longer holds the arrow keys.
    Hold ⌥ and press ⇥ again: the panel shows one row, and releasing ⌥ closes it.
14. Open three windows in an app and minimise one. In that app, hold ⌥ and press ⇥, keep ⌥ down until
    the panel shows, then press Esc: all three windows are listed. Turn off Include Minimised Windows
    in the menu and do the same: only the other two are listed. Quit OptTab and open it again: the
    menu item is still unchecked, and the app's panel still lists two. Turn the setting on again: all
    three are listed, with the minimised one last. Press Esc, then tap ⌥⇥ quickly: it switches to the
    other open window, and the minimised one stays in the Dock. Hold ⌥ and press ⇧⇥: the panel opens
    with the minimised one selected. Press Esc.
15. Hold ⌥, press ⇥ and click the gear: the panel closes, the menu opens in its place, and the app in
    front stays in front. Release ⌥: the menu stays open and no window changes. Choose an item, and
    separately close the menu with Esc and with a click elsewhere. Then type: the text goes to the same
    window as before. Repeat with a long click on the gear, on a second display, and with VoiceOver,
    which reads the gear as Settings.
16. Turn off Show Icon in Menu Bar, once from the menu bar and once from the gear: the icon goes away
    and ⌥⇥ still works. Open OptTab again from Finder: the icon is back, the setting is checked, and no
    guide appears. Hide the icon, quit OptTab and open it: the icon stays hidden. Open it again: the
    icon is back. Hide it, remove the access and open OptTab again: the icon is back and the guide opens.
17. With one window open, hold ⌥ and press ⇥: the panel shows one row with the dot and a bold title.
    Release ⌥, and separately press Esc and click the row: the panel closes and nothing else changes.
    Tap ⌥⇥ quickly: no panel flashes. In a dialog of the app that the panel does not list, do the first
    step again: the row has no dot, and releasing ⌥ brings the window forward. Open the
    panel again and click the gear: the menu opens.
18. Put the pointer where a row will be and open the panel: that row is not selected. Touch the mouse
    lightly: still nothing. Move it over the rows: the selection follows. Press ⇥ or an arrow key with
    the pointer still: the selection moves on from that row and does not jump back. Move the pointer off
    the panel: the selection stays. Release ⌥: it switches to the selected window, and typing goes there.
    In a long list, scroll with the pointer still: the row that comes under it is not selected.

If the keys do nothing, open the menu (if its icon is hidden, open OptTab again first): it says so if
the hotkeys could not be registered. If it does not, watch the log below while pressing ⌥⇥ in an app:

- A line with window counts: the key arrived and the windows were read. With no listed window, or only
  minimised ones while Include Minimised Windows is off, no panel opens.
- An error: the line names what failed, such as access or an Accessibility call.
- Nothing: this alone does not show the cause. Try again with an app in front and no panel open. If
  there is still nothing, see Conflicts.

## Logs

    log stream --level info --predicate 'subsystem == "local.opttab"'

Logs contain process ids, window counts and error codes, but no window titles.
