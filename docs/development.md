# Development

[README](../README.md#install) has the build requirements and the build command. This page has the tests,
signing and logs. [How it works](how-it-works.md) explains the behaviour.

## Tests

    swift test                    # unit tests
    swift run LiveTest            # drives the core against its own small test windows

`LiveTest` is a developer tool and is not part of the app. Without options, and with `--full-screen` or `--keys`, it
needs the Accessibility permission for the terminal it runs in. While the terminal has the permission, every program
you run in it can control other apps too. If you gave it only for `LiveTest`, remove it when you are done. `--render`
and `--strings` need no permission. `LiveTest` also has:

    swift run LiveTest --full-screen                  # switch to and from a full screen test window
    swift run LiveTest --keys build/OptTab.app        # test the built app with real keys and a click
    swift run LiveTest --render <folder> Resources    # draw the panel and guide with made-up titles
    swift run LiveTest --strings build/OptTab.app     # check the languages, icon and licence notice in a built app

Every pull request that changes more than `website/` or Markdown files runs the unit tests, builds the app and runs
`--strings` and `--render` on GitHub. Run the tests that need the permission yourself. Nobody looks at the images there.

The full screen test takes over the screen for about 20 seconds.

The keys test takes over the front app, the keyboard and the pointer for about 15 seconds: do not type or move
the mouse meanwhile. Quit OptTab first, because the test does not start while another copy runs. It opens its own
test app with three windows and starts the given OptTab itself. On macOS 27.3, that OptTab worked with the
terminal's Accessibility permission, also with an ad hoc signature. Your stored settings are not used for what it
tests, and are not changed. If another app comes to the front, even briefly, it releases ⌥, sends nothing more
and fails. It covers these parts of the [manual tests](#manual-tests), only with its own windows:

- 1 and 2: a quick tap switches to the next window without the panel, and with ⌥ held, ⇥ selects a window in the
  panel and no window changes until ⌥ is released.
- 4: Esc closes the panel and changes nothing.
- 15: a click on the gear closes the panel and opens the menu, which stays open when ⌥ is released. Esc closes
  it, and the front app and its window stay the same.

Rendering also checks that the panel follows a light or dark mode change and looks different in the
two modes, that VoiceOver gets the panel's texts in every language, with the place of a Finder folder and
the words of a private browser window, that the guide's headline, message and main button are
translated, that the button named in its last step is in bold, that no text of the guide is cut off or covered, and that its text and main button stay in place from slide to slide. It fails if an image cannot be drawn. Glass is drawn as
a flat fill in these images, so they do not show how translucent the panel is on screen.

The linker may warn about missing search paths under `/Library/Developer/CommandLineTools/Developer`.
This package does not set those paths.

## Signing with a certificate

The default signature is ad hoc. macOS then usually ties the permission to that exact build, so
expect to grant it again after each rebuild: remove the old entry from the list first. Signing every
build with the same self-signed certificate avoids this: on macOS 27.3.1, the permission stayed after a
build with changed code replaced the app. To set it up:

1. In Keychain Access, choose Certificate Assistant > Create a Certificate.
2. Enter a name, for example `OptTab Local`; Identity Type: Self-Signed Root; Certificate Type:
   Code Signing.
3. In Keychain Access, open the private key of the certificate, and under Access Control choose Confirm
   before allowing access. Leave `codesign` out of the list of apps that are always allowed.
4. Build with `CODESIGN_IDENTITY="OptTab Local" scripts/build-app.sh`. macOS asks before it uses the key:
   choose Allow, never Always Allow.

Protect the key, because the permission then depends on it. macOS recognises OptTab only by its identifier,
`local.opttab`, and the certificate (`codesign -d -r- build/OptTab.app` shows this). So another program
signed with the same key and identifier should also get OptTab's permission (from Apple's
[TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), not
tested). With Always Allow, any program you run could use `codesign` to sign like that without a question.

- Use the certificate only for OptTab.
- Deny a question about the key that appears when you are not building.
- With these settings macOS asks at every signing, so a build cannot run unattended.

An ad hoc signature does not have this weakness, because no key can make another program match it. The price
is that you usually have to grant the permission again after a change.

## Releasing

The [Release](https://github.com/mtskf/opt-tab/actions/workflows/release.yml) workflow tests and builds the
app for Apple silicon and Intel, and publishes it as `OptTab.zip`, which the website links to. Choose Run
workflow there and enter a version such as `1.0.0`. The tag is made only when everything has worked. A pull
request that changes the workflow or `scripts/build-app.sh` runs it too, without publishing.

After a release, run the [Cask](https://github.com/mtskf/homebrew-tap/actions/workflows/cask.yml) workflow in
the Homebrew tap. It moves the `opt-tab` cask to the new version. Until then Homebrew installs the old one.

The app has an ad hoc signature and is not notarised, because that needs a paid Apple Developer membership.
So macOS stops it the first time, and usually asks for the permission again after an update.

## Logs

    log stream --level info --predicate 'subsystem == "local.opttab"'

Logs contain process ids, window counts and error codes, but no window titles.

## If the keys do nothing

Open the menu (if its icon is hidden, open OptTab again first): it says so if the hotkeys could not be
registered. If it does not, watch the [log](#logs) while pressing ⌥⇥ in an app:

- A line with window counts: the key arrived and the windows were read. With no listed window, or only
  minimised ones while Include Minimised Windows is off, the panel says No open windows, but not if
  another line says that something could not be read or took too long.
- An error: the line names what failed, such as access or an Accessibility call.
- Nothing: this alone does not show the cause. Try again with an app in front and no panel open. If
  there is still nothing, see [Conflicts](../README.md#conflicts).

## Manual tests

Automated tests cover the selection logic, including one window, no window and the pointer, which windows of other
Spaces are listed and where Finder's folders are, with stand-in apps, the panel's rows, short titles, header, gear, scrolling and size, the menu
items for the icon and the appearance, what opening OptTab again does, and restoring and raising the test app's windows.
Only the [keys test](#tests) sends real keys and a click, for a few of the steps below. Nothing automated covers
the rest of the keys and the mouse, or the system settings. Most items were checked in December 2026 on
macOS 27.3, with test windows and mostly with keys and clicks sent by a script. These parts have not been tested yet:

- 8: everything about Appearance in the app itself. A test program showed only that the panel can be read in light
  mode over white and black while macOS is dark, and that macOS keeps its own appearance for the menu bar item.
- 9 to 12, everything with VoiceOver, and all steps that remove the access.
- 5: the long list in VS Code.
- 6: the quick taps in Chrome and Finder. VS Code came to the front during this test, most likely because it was in
  use on the same Mac at that time. It did not happen in 48 such switches of Chrome on a separate Mac with macOS 26.7.
- 15: the steps on a second display. Choosing an item, closing the menu with a click elsewhere, typing afterwards and
  keeping the button down have not been repeated since the panel was changed to go away before the menu opens. A
  click on the gear and Esc have, with the keys test.
- 17: the dialog that the panel does not list.
- 20: the second profile, the Guest window and Obsidian.

Repeat 1 to 5 for Chrome, Finder and VS Code:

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
8. With Appearance on Auto, switch macOS between light and dark mode while OptTab runs: the panel, the guide
   and the menu follow. Choose Light, and separately Dark, once from the menu bar and once from the gear: all
   three change at once, stay so when macOS switches, and are easy to read over light and dark windows. The
   choice has the check mark, also after quitting and opening OptTab again. The menu bar icon keeps the colour
   of the other icons there, whatever the setting. Choose Auto: OptTab follows macOS again.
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
    window as before. Press the gear and keep the button down: the menu opens. Release over an item: it is
    chosen. Do it again and release outside the menu: it closes. Repeat the first step on a second display,
    and with VoiceOver, which reads the gear as Settings.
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
19. Close all Finder windows and click the desktop. Hold ⌥ and press ⇥: the panel shows Finder's name and No
    open windows, without a highlight or a dot. Press ⇥ and the arrow keys, and click the text: nothing
    changes. Release ⌥: it closes. Tap ⌥⇥ quickly: it opens, and closes after about a second. Tap ⌥⇥ twice
    quickly: it opens once and does not flicker. Tap again and press Esc alone, and separately go to another
    app: it closes at once. Press Esc in that app: it works as usual. Hold ⌥, press ⇥ and click the gear:
    the menu opens. Repeat the first step in an app whose windows are all minimised, with Include
    Minimised Windows off. If OptTab was in front, Finder comes back and no panel shows.
20. Open the panel in an app with a title that is too long for its row: it is cut at its end. In Chrome with one
    profile, the rows have neither the browser's name nor the profile. Open a window of a second profile: the
    rows now end with the profiles, also after a long title. Open an Incognito window: its row has a hat with
    glasses before the title, also when the title is long or the window is minimised, and VoiceOver reads
    Incognito. Open a Guest window: its row ends with (Guest). With two cmux windows and with Obsidian, the rows do not have the app's name.
21. In Finder, show the path bar and open two folders with the same name in different places, one of them deep
    in others. Hold ⌥ and press ⇥: each row gets the place of its folder in small grey text, with `/` at the end,
    and neither the rows nor the selection move. Repeat with a file selected, with one window minimised, and with a search: the search
    has only its title. With VoiceOver, the place is read after the title. Tap ⌥⇥ quickly, and separately
    release ⌥ as soon as the panel shows: the switch is as quick as in another app. Hide the path bar: Finder
    hides it only in the front window, and only the row of that window has just its title.

## Website

The website is the `website` folder: plain HTML, CSS and JavaScript with no build step. To see it:

    python3 -m http.server -d website     # then open http://localhost:8000

- `index.html` is the English page and `ja/index.html` the Japanese one. Change both together.
- `alttab/index.html` and `ja/alttab/index.html` compare OptTab with AltTab. Check them, and their date, after a
  release of either app that changes something in the table.
- `card.png` and `ja/card.png` (1200 × 630) are what X and other sites show for a link. Update the `og:` tags
  of the page together with its title and description.
- After a change to the Japanese text, run `scripts/website-fonts.sh`. The font holds only the kanji that
  the page uses, and any other one appears in the system font.
- A push to `main` that changes the folder puts it on GitHub Pages, through
  [website.yml](../.github/workflows/website.yml).
