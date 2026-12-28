# OptTab

A small macOS menu bar app that switches between the windows of the current app, including full screen
windows, windows on other Spaces and windows minimised to the Dock. The keys work like Cmd+Tab, but the
panel is a list of window titles under the app's name. It follows the system light or dark mode, or stays
in the one you choose. The text is in English, Japanese or Simplified Chinese, following the system
language, with English for any other language, including Traditional Chinese.

[Website](https://mtskf.github.io/opt-tab/) · [日本語のサイト](https://mtskf.github.io/opt-tab/ja/)

<img src="docs/images/panel.png" width="560" alt="The OptTab panel: an app's name above a list of its window titles. The current window is bold with a blue dot, the selected one is highlighted, and icons mark full screen and minimised windows.">

| Key | Action |
| --- | --- |
| Hold ⌥, press ⇥ | Show the windows; ⇥ again moves forward |
| ⌥⇧⇥ | Move backward |
| ↑ ↓, or ← → | Move the selection: ↑ and ← backward, ↓ and → forward |
| Move the pointer onto a row | Select that window |
| Release ⌥, or click | Switch to the window, restoring it if minimised |
| Esc | Cancel |

A quick ⌥⇥ tap switches without showing the panel. In an app without open windows, the panel
says so. [How it works](docs/how-it-works.md) has the order of the windows and other details. To work on
OptTab, see [Development](docs/development.md).

## Install

OptTab runs on macOS 14 or later. Read [Security](#security) first. Then install it in one of two ways:

- With [Homebrew](https://brew.sh): `brew install --cask mtskf/tap/opt-tab`. Mind the hyphen: `opttab`, from
  another tap, is a different app with the same name. If you already have `OptTab.app` in `/Applications`,
  quit it and move it to the Trash first.
- Or download [OptTab.zip](https://github.com/mtskf/opt-tab/releases/latest/download/OptTab.zip), open it,
  and move `OptTab.app` to `/Applications`.

OptTab is not notarised by Apple, so macOS stops it the first time, also after an install with Homebrew:

1. Open OptTab, and choose Done in the warning.
2. In System Settings > Privacy & Security, scroll down, choose Open Anyway, and then Open.

A short guide shows how to use OptTab and how to give it the permission it needs. OptTab does nothing
without that permission. It needs no Screen Recording or Input Monitoring permission. After an update,
expect to grant the permission again: remove the old entry from the list first.

### Build it yourself

You need the Xcode Command Line Tools and the macOS 27.3 SDK or later; an older SDK fails to compile.
Xcode is not required.

    git clone https://github.com/mtskf/opt-tab.git
    cd opt-tab
    scripts/build-app.sh          # creates build/OptTab.app

The checks in [Security](#security) run on the app in `build`. Then move `build/OptTab.app` to
`/Applications` and open it.

After a rebuild, expect to grant the permission again: remove the old entry from the list first. Signing
every build with [your own certificate](docs/development.md#signing-with-a-certificate) avoids this.

### Permission

On macOS 27.3 and later:

1. Choose Open System Settings on the guide's last slide. It leads to Privacy & Security > System & App
   Protection Override.
2. Press + and choose OptTab: under Recently Requested, or with Choose App… from Applications.
3. Choose Override System Protections to allow all apps, or Choose Apps to allow only some. The second
   gives OptTab less access. Then confirm the warnings. They are expected, because this permission is
   powerful.

If you allowed only some apps, pressing ⌥⇥ in another one opens the guide with that app's name.

Before macOS 27.3, the last slide leads to Privacy & Security > Accessibility instead. Turn on OptTab
there. The permission then covers all apps.

## Settings

Click the menu bar icon, or the gear at the top right of the panel while you hold ⌥. The menu has:

- Include Minimised Windows: whether the panel lists them.
- Show Icon in Menu Bar: turn it off to hide the icon. OptTab keeps running. To bring the icon back,
  open OptTab again from Finder or Spotlight while it is running.
- Appearance: Auto follows the system. Light and Dark keep OptTab's panel, guide and menus in that mode.
- Launch at Login.
- OptTab Guide… (and the state of the permission before macOS 27.3), and Quit OptTab.

## Conflicts

- A Karabiner-Elements rule for Option+Tab must be disabled, or OptTab never sees the key.
- Other switchers that use Option+Tab, such as AltTab or the other app named OptTab (`opttab` from
  `konaito/tap`), must be quit.
- If Karabiner maps `right_option` to `fn`, as on the author's Mac, only the left Option key works.

If the keys still do nothing, [these checks](docs/development.md#if-the-keys-do-nothing) can help.

## Limits

- macOS lists only an app's windows on the current Space. OptTab finds the others from memory and from
  the app's Window menu. Such a window can be missing, have several rows or lack its full screen mark,
  or the wrong one can be chosen. [The details](docs/how-it-works.md#windows-on-other-spaces) say when.
- Dialogs and utility panels are left out, except a dialog that is minimised.
- If an app does not answer, a request to it gives up after 1 second. The switch can then do nothing, or
  show fewer windows or no titles. An app that answers slowly can hold OptTab up for longer.

## Security

- Accessibility access is powerful: an app that has it can read the contents of the apps it covers and
  control them. macOS does not narrow it to what OptTab does. From macOS 27.3 you can limit it to chosen
  apps. Access to all apps, the only choice before 27.3, also lets an app see what is on screen and what
  you type.
- OptTab uses it to read, when you press ⌥⇥, the front app's window list (if OptTab itself is in front,
  that of the app you came from), and each window's type, title, minimised, full screen and main state,
  which one is focused, and the titles of its tabs; and to restore, make main and raise the window you
  choose. To recognise tabs, OptTab also reads the types of the elements directly inside each window and
  its tab groups, and which tab buttons are selected.
- In Finder only, when the panel opens, it also reads the names in the path bar of each window (the folders
  down to the window's own, and a selected file), and the location of the folder that contains the
  window's. It shows that location in the row and drops it with the titles. It is not logged, stored or
  sent.
- It also reads the same app's menus, from the right, until it finds the one that lists the windows. Of
  each menu item it reads only what kind of command it is, and the title and mark of those that stand
  for a window. It presses such an item only if you choose a window that nothing else leads to. Just
  before, it checks again that the item stands for a window and has the same title, and otherwise does
  nothing. macOS has no way to check and press in one step, so a menu that changes in that instant could
  still get in between.
- Titles are read when a switch starts and when the panel opens, and once more in the menu when you
  choose a window that is known only from there. They are dropped when the panel has closed and the
  switch to the chosen window is done. They are not logged, stored or sent.
- Between switches, OptTab keeps only references to windows, in memory. It removes those of closed windows
  the next time it reads that app's windows to the end, and those of apps that have quit the next time it
  can read any app's windows. If an app stops answering during a read, older references stay until a later
  one succeeds. Quitting OptTab clears them all.
- The app stores three settings: whether to include minimised windows, whether to show the menu bar
  icon, and the appearance. macOS also remembers for the app whether that icon is visible.
- Hotkeys are registered with the system, which reports only those combinations. Esc and the four arrow
  keys are registered only during a switch, and the Option key state is read only during a switch. When
  the panel says that there are no open windows, that lasts until it closes. There is no event tap and
  no keyboard monitoring.
- The pointer's position is read once when the panel opens. After that, macOS reports its movement to
  the panel only while it is over the panel. The mouse is not monitored elsewhere.
- There is no network code, third-party code, shell execution or AppleScript. Only the drawing of
  [one icon](#license) comes from elsewhere.

Check it yourself:

    otool -L build/OptTab.app/Contents/MacOS/OptTab       # linked frameworks
    codesign -d --entitlements - build/OptTab.app         # prints no entitlements
    codesign -dv build/OptTab.app 2>&1 | grep flags       # includes "runtime"
    grep -rnE 'URLSession|NWConnection|CFSocket|import Network|http|Process\(|NSAppleScript|CGEvent\.tap|GlobalMonitor' Sources

The last command should print nothing. The app is not sandboxed, and it is not notarised.

## License

[MIT](LICENSE). The icon for private browser windows comes from [Lucide](https://lucide.dev), under the ISC
licence in [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt), which is also inside the app.
