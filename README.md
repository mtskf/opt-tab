# OptTab

A small macOS menu bar app that switches between the windows of the current app, including
windows minimised to the Dock. It looks and works like Cmd+Tab, but for one app's windows, and
follows the system light or dark mode.

| Key | Action |
| --- | --- |
| Hold ⌥, press ⇥ | Show the windows; ⇥ again moves forward |
| ⌥⇧⇥ | Move backward |
| ← → | Move the selection |
| Release ⌥, or click | Switch to the window, restoring it if minimised |
| Esc | Cancel |

A quick ⌥⇥ tap switches without showing the panel. The order is fixed when the switch starts,
with the current window first.

## Known issue

The app lists only windows with the Accessibility subrole `AXStandardWindow`. Plain AppKit
windows were seen to report `AXDialog` while minimised (macOS 27.3), so those are missing from
the list. Minimised VS Code and Chrome windows report `AXStandardWindow` and are listed.

## Build

Needs the Xcode Command Line Tools; Xcode is not required.

    scripts/build-app.sh          # creates build/OptTab.app
    swift test                    # unit tests
    swift run LiveTest            # drives the core against its own small test windows

`LiveTest` needs the Accessibility permission for the terminal it runs in. It is a developer tool
and is not part of the app. `swift run LiveTest --render <folder>` draws the panel with made-up
titles into PNG files and checks that it follows a light or dark mode change.

The linker may warn about missing search paths under `/Library/Developer/CommandLineTools/Developer`.
This package does not set those paths.

## Permission

1. Move `build/OptTab.app` to `/Applications` and open it.
2. Choose Open Settings and turn on OptTab in System Settings > Privacy & Security >
   Accessibility. macOS may also show its own dialog.
3. Choose Recheck, in the alert or in the menu.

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
- Each switch reads the windows of the front app only. Dialogs and utility panels are left out.
- If an app does not answer, each request to it gives up after 1 second.

## Security

- Accessibility is a powerful permission. macOS does not narrow it: an app that has it can read
  the contents of other apps' windows and control them.
- OptTab uses it to read the front app's window list, and each window's type, title, minimised and
  main state, and which one is focused; and to restore, make main and raise the window you choose.
- Titles are read when the panel opens and dropped when it closes. They are not logged, stored or
  sent. The only setting the app stores is whether to include minimised windows.
- Hotkeys are registered with the system, which reports only those combinations. Esc and the arrows
  are registered only during a switch, and the Option key state is read only during a switch. There
  is no event tap and no keyboard monitoring.
- There is no network code, third-party code, shell execution or AppleScript.

Check it yourself:

    otool -L build/OptTab.app/Contents/MacOS/OptTab       # linked frameworks
    codesign -d --entitlements - build/OptTab.app         # prints no entitlements
    codesign -dv build/OptTab.app 2>&1 | grep flags       # includes "runtime"
    grep -rnE 'URLSession|NWConnection|CFSocket|import Network|http|Process\(|NSAppleScript|CGEvent\.tap|GlobalMonitor' Sources

The last command should print nothing. The app is not sandboxed, and it is not notarised.

## Manual tests

Automated tests do not cover real key presses, the panel on screen or keyboard focus in real apps.
Repeat for Chrome, Finder and VS Code:

1. Open 3 or more windows. Hold ⌥ and press ⇥ repeatedly: every window is reached, and it wraps.
   Repeat with ⇧, and with ← and →. Nothing moves until ⌥ is released.
2. Tap ⌥⇥ quickly: it switches to another window and the panel does not flash. Type: the text goes
   to the new window.
3. Minimise two windows and select one: only that one is restored, and typing goes to it.
4. Press Esc, and separately click a tile.
5. With one window open, ⌥⇥ does nothing. With one minimised window, it is restored.
6. Open the panel over a full screen app and on a second display.
7. Quit the app, or close a window, while the panel is open: the panel goes away or the switch does
   nothing.
8. Switch between light and dark mode while OptTab runs: the panel follows.
9. Turn off the permission: ⌥⇥ does nothing, and the icon becomes a warning once the menu is opened.

If the keys do nothing, try Next Window Now in the menu. If that works, the fault is in the hotkey;
if not, it is in the Accessibility calls.

## Logs

    log stream --level info --predicate 'subsystem == "local.opttab"'

Logs contain process ids, window counts and error codes, but no window titles.
