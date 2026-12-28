⌘Tab on a Mac switches between apps, and only apps. If you have three browser windows and two editor windows open, it can't take you to one particular window. macOS also has ⌘`` ` ``, which steps through the windows of the current app, but it shows no list, so you find out which window is next by landing on it.

I wanted to pick a window from a list, the way Alt+Tab works on Windows. So I built **OptTab**, a small, free and open source Mac app that adds **⌥Tab** next to the ⌘Tab you already use.

![OptTab in use: holding Option and pressing Tab opens a list of the current app's window titles, and letting go switches to the selected one](IMG_DEMO)

Hold ⌥, press ⇥, and the windows of the app you're in appear as a list of titles. Let go on the one you want, and you're there.

This post covers what it does, and then the part I think is more useful to other Mac developers: how to list windows that macOS doesn't tell you about.

## ⌘Tab for apps, ⌥Tab for windows

![On the left, the Command+Tab app switcher built into macOS. On the right, the Option+Tab window list from OptTab](IMG_PAIR)

⌘Tab stays exactly as it is, because it belongs to macOS. OptTab only adds the second half. Your fingers do almost the same thing, one key over:

- **Hold ⌥ and press ⇥** to move down the list, and add ⇧ to move back up.
- **Tap ⌥⇥ once** to jump straight to the next window, without the list.
- **Use the arrow keys or the mouse** if you prefer.

Because the list shows titles, two code or document windows that look the same are still easy to tell apart. It also includes minimised windows, full screen windows and windows on other Spaces.

That last part turned out to be the interesting one to build.

## The Accessibility API only returns the current Space

Getting an app's windows looks easy:

```swift
let app = AXUIElementCreateApplication(pid)
var value: CFTypeRef?
let error = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
let windows = value as? [AXUIElement] ?? []
```

But this returns only the windows on the current Space. A full screen window has a Space of its own, so it's missing too. OptTab fills the gap in two ways.

### 1. Remember every window it has seen

An `AXUIElement` reference keeps working after its window moves to another Space. So each time OptTab lists an app's windows, it keeps the references and adds them to the next list. A closed window no longer returns a subrole, which is how OptTab knows to drop it.

This misses any window that was already on another Space when OptTab started.

### 2. Read the app's Window menu

Most apps list their windows in the Window menu, including the ones on other Spaces, and the Accessibility API can read menus.

The menu's name depends on the language, so searching for "Window" isn't reliable. The identifier of each item is. For an item that brings a window forward, it's the name of the AppKit action:

```swift
/// Whether a menu item brings a window to the front
func isWindowItem(_ item: AXUIElement) -> Bool {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(item, kAXIdentifierAttribute as CFString, &value)
    return value as? String == "makeKeyAndOrderFront:"
}
```

If you pick a window that OptTab knows only from the menu, it sends `kAXPressAction` to that menu item.

## Merging the two lists

Now the same window can show up twice, and a menu item doesn't say which window it belongs to. There are only two clues: the title, and the mark beside it.

| Mark | Meaning |
| --- | --- |
| ✓ | The current window |
| ◆ | A minimised window |

OptTab ranks each pair by how well the title and the mark agree, and matches the best pairs first. Some apps, Chrome among them, shorten long titles in the menu with a "…" in the middle, so it checks for shortened titles as well.

This has a limit. If several windows share the same title, one on another Space can be missing, or the wrong one can be chosen.

## Two surprises

**A slow app makes the switcher slow.** Every menu item is a separate request to the other app. All of them together usually take 10 to 60 ms, but an app that is slow to answer would hold up the switch. So OptTab stops searching the menu after 0.3 seconds and shows the list without it. Each single request also has a limit of one second:

```swift
AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
```

**Minimised windows say they are dialogs.** OptTab leaves dialogs out by keeping only windows with the subrole `AXStandardWindow`. But on macOS 27.3, AppKit windows report `AXDialog` for as long as they are minimised, so they vanished from the list. The fix is to accept a dialog if it's minimised:

```swift
func isSwitchable(subrole: String?, isMinimised: Bool) -> Bool {
    subrole == kAXStandardWindowSubrole
        || (isMinimised && subrole == kAXDialogSubrole)
}
```

The price is that a real dialog also appears in the list while it's minimised.

## What it asks for, and what it doesn't

A window switcher needs a powerful permission. I wasn't comfortable adding screen recording and background network traffic on top of that, which was my other reason for building a small one of my own.

- **No Screen Recording permission.** The list shows titles, not thumbnails.
- **No network code.** That also means no automatic updates: you download new versions yourself.
- **Window titles are never saved or logged.**
- **It does need the Accessibility permission**, which lets an app read and control other apps. On macOS 27.3 and later, you can limit it to the apps you choose.

If you'd rather see thumbnails, or the windows of all your apps in one list, [AltTab](https://alt-tab.app/) is a better fit. It's open source too.

## Try it

OptTab runs on macOS 14 or later and is MIT licensed.

1. Download [OptTab.zip](https://github.com/mtskf/opt-tab/releases/latest/download/OptTab.zip), open it, and move OptTab to your Applications folder.
2. Open it. macOS shows a warning, because the app isn't notarised by Apple. Choose **Done**.
3. In **System Settings > Privacy & Security**, scroll down, choose **Open Anyway**, and then **Open**.
4. A short guide in the app helps you grant the Accessibility permission.

If you would rather not run a build that isn't notarised, you can read the code and [build it yourself](https://github.com/mtskf/opt-tab#build-it-yourself). If you use another switcher on ⌥Tab, such as AltTab, quit it first.

{% github mtskf/opt-tab no-readme %}

There's a live demo on the [website](https://mtskf.github.io/opt-tab/), and [How it works](https://github.com/mtskf/opt-tab/blob/main/docs/how-it-works.md) has the remaining edge cases.

Do you know a more reliable way to find windows on other Spaces with public APIs? And if an app doesn't behave with ⌥Tab, which one is it? I'd like to hear about both in the comments.

*AI disclosure: Claude helped build OptTab, and it wrote this post from my reasons for making the app and from the source code.*
