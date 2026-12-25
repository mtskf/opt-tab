# OptTab

A small macOS menu bar app that switches between the windows of the current app, including
windows minimised to the Dock. The keys work like Cmd+Tab, but the panel is a list of window titles
under the app's name. It follows the system light or dark mode. The text is in English or Japanese,
following the system language, with English for any other language.

| Key | Action |
| --- | --- |
| Hold ⌥, press ⇥ | Show the windows; ⇥ again moves forward |
| ⌥⇧⇥ | Move backward |
| ↑ ↓, or ← → | Move the selection: ↑ and ← backward, ↓ and → forward |
| Release ⌥, or click | Switch to the window, restoring it if minimised |
| Esc | Cancel |

A quick ⌥⇥ tap switches without showing the panel. The order is fixed when the switch starts,
with the current window first. In the panel, a bold title and a dot in the accent colour mark
the current window and stay there while the selection moves. A Dock icon marks minimised windows. A
title that is too long for its row is shortened in the middle. A long list scrolls to keep the
selection in view.

## Build

Needs the Xcode Command Line Tools with the macOS 27.3 SDK or later; Xcode is not required. An
older SDK fails to compile. The built app still targets macOS 14 or later.

    scripts/build-app.sh          # creates build/OptTab.app
    swift test                    # unit tests
    swift run LiveTest            # drives the core against its own small test windows

`LiveTest` needs the Accessibility permission for the terminal it runs in. It is a developer tool
and is not part of the app. It also has:

    swift run LiveTest --render <folder> Resources    # draw the panel and guide with made-up titles
    swift run LiveTest --strings build/OptTab.app     # check the languages and icon in a built app

Rendering also checks that the panel follows a light or dark mode change and looks different in the
two modes, and that VoiceOver gets its texts in both languages. It fails if an image cannot be
drawn. Glass is drawn as a flat fill in these images, so they do not show how translucent the panel is
on screen.

The linker may warn about missing search paths under `/Library/Developer/CommandLineTools/Developer`.
This package does not set those paths.

## Permission

Move `build/OptTab.app` to `/Applications` and open it. A short guide opens.

### macOS 27.3 and later

The permission is in Privacy & Security > System & App Protection Override. The guide leads there:

1. Choose Open System Settings in the guide.
2. Press + and choose OptTab: under Recently Requested, or with Choose App… from Applications.
3. Choose Override System Protections to allow all apps, or Choose Apps to allow only some. The
   second gives OptTab less access. Then confirm the warnings. They are expected, because this
   permission is powerful.

The guide notices the change within about a second. If you allowed only some apps, pressing ⌥⇥ in
another app opens the guide, which names the app to add.

- An app without a bundle identifier cannot be added on its own. It needs access to all apps.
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

The permission covers all apps. Choose Open System Settings in the guide and turn on OptTab under
Privacy & Security > Accessibility. The guide notices this within about a second.

### If the guide is closed

Open OptTab again from Finder or Spotlight, or choose the guide in the menu. Pressing ⌥⇥ in an app
without access also opens it.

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

- Windows on other Spaces, including full screen ones, may be missing: the Accessibility API
  generally lists only windows on the current Space.
- Each switch reads the windows of the front app only. Dialogs and utility panels are left
  out, except a dialog that is minimised: AppKit windows report themselves as dialogs
  (`AXDialog`) while minimised (seen on macOS 27.3), so the two cannot be told apart.
- If an app does not answer, the request gives up after 1 second and OptTab stops reading: the
  switch does nothing, or the panel shows the remaining windows without titles. An app that answers
  slowly can still hold OptTab up for longer, because each request has its own limit.

## Security

- Accessibility access is powerful: an app that has it can read the contents of the apps it covers
  and control them. macOS does not narrow it to what OptTab does. From macOS 27.3 you can limit it to
  chosen apps. Access to all apps, the only choice before 27.3, also lets an app see what is on
  screen and what you type.
- OptTab uses it to read the front app's window list, and each window's type, title, minimised and
  main state, and which one is focused; and to restore, make main and raise the window you choose.
- Titles are read when the panel opens and dropped when it closes. They are not logged, stored or
  sent. The only setting the app stores is whether to include minimised windows.
- Hotkeys are registered with the system, which reports only those combinations. Esc and the four
  arrow keys are registered only during a switch, and the Option key state is read only during a
  switch. There is no event tap and no keyboard monitoring.
- There is no network code, third-party code, shell execution or AppleScript.

Check it yourself:

    otool -L build/OptTab.app/Contents/MacOS/OptTab       # linked frameworks
    codesign -d --entitlements - build/OptTab.app         # prints no entitlements
    codesign -dv build/OptTab.app 2>&1 | grep flags       # includes "runtime"
    grep -rnE 'URLSession|NWConnection|CFSocket|import Network|http|Process\(|NSAppleScript|CGEvent\.tap|GlobalMonitor' Sources

The last command should print nothing. The app is not sandboxed, and it is not notarised.

## Manual tests

Automated tests cover the selection logic, the panel's rows, header, scrolling and size, and
restoring and raising the test app's windows. They do not cover the keys, the mouse and the system
settings below. Items 1 to 4 and the long list in 5 were checked once with test windows on macOS
27.3, in dark mode, but only the arrows went through the whole list, not ⇥. The rest has not been
tested yet. Repeat 1 to 5 for Chrome, Finder and VS Code:

1. Open 3 or more windows. Hold ⌥ and press ⇥ repeatedly: every window is reached, and it wraps.
   Repeat with ⇧, with ↑ and ↓, and with ← and →. No window changes until ⌥ is released.
2. Tap ⌥⇥ quickly: it switches to another window and the panel does not flash. Type: the text goes
   to the new window.
3. Minimise two windows and select one: only that one is restored, and typing goes to it.
4. Press Esc, and separately click a row.
5. With one window open, ⌥⇥ does nothing. With one minimised window, it is restored.
   With more windows than fit in the list, move past both ends: the selected row stays in view.
6. Open the panel over a full screen app and on a second display.
7. Quit the app, or close a window, while the panel is open: the panel goes away or the switch does
   nothing.
8. Switch between light and dark mode while OptTab runs: the panel follows.
9. Open OptTab without any access: the guide appears and stays above System Settings. Follow its
   steps: OptTab can be added, and the guide changes to ready. Allow only some apps, then press ⌥⇥
   in another one: the guide names that app, and changes when you add it. Remove the access: ⌥⇥
   opens the guide again.
   Close the guide, then open OptTab again from Finder: the guide returns.
   Click the guide, then switch with ⌥⇥: typing goes to the chosen window, not to the guide.
10. Turn on Reduce Motion, Reduce Transparency and Increase Contrast in turn, and check the panel.
11. Use the guide with the keyboard only, and with VoiceOver.
12. Turn on Launch at Login, then log out and in.
13. With two or more Finder windows open, open OptTab again from Finder, then close the guide. Press
    ⌥⇥, then type: the text goes to the chosen Finder window. If OptTab was still in front, the first
    press only brings Finder back, and the second one switches. Repeat with ⌥⇧⇥.
14. Open three windows in an app and minimise one. In that app, hold ⌥ and press ⇥, keep ⌥ down until
    the panel shows, then press Esc: all three windows are listed. Turn off Include Minimised Windows
    in the menu and do the same: only the other two are listed. Quit OptTab and open it again: the
    menu item is still unchecked, and the app's panel still lists two. Turn the setting on again: all
    three are listed.

If the keys do nothing, open the menu: it says so if the hotkeys could not be registered. If it does
not, watch the log below while pressing ⌥⇥ in an app:

- A line with window counts: the key arrived and the windows were read. With one listed window there is
  nothing to switch to, unless it is minimised and Include Minimised Windows is on.
- An error: the line names what failed, such as access or an Accessibility call.
- Nothing: this alone does not show the cause. Try again with an app in front and no panel open. If
  there is still nothing, see Conflicts.

## Logs

    log stream --level info --predicate 'subsystem == "local.opttab"'

Logs contain process ids, window counts and error codes, but no window titles.
