// Usage:
//   LiveTest                 drive the core against its own fixture windows
//   LiveTest --full-screen   switch to and from a full screen window; takes over the screen for 20 s
//   LiveTest --keys <OptTab.app>                test a built app with real keys and a click; takes over both for 15 s
//   LiveTest --icon <iconset folder>            write the app icon, for the build script
//   LiveTest --strings <OptTab.app>             check the translations in a built app
//   LiveTest --render <dir> <Resources folder>  draw the interface with made-up titles into PNG files
// Only --full-screen and --keys take focus from the app in use; the other fixture never activates.
import AppKit

switch CommandLine.arguments.dropFirst().first {
case "--fixture": MainActor.assumeIsolated { runFixture() }
case "--full-screen-fixture": MainActor.assumeIsolated { runFrontFixture(fullScreen: true) }
case "--front-fixture": MainActor.assumeIsolated { runFrontFixture(fullScreen: false) }
case "--full-screen": MainActor.assumeIsolated { runFullScreenTest() }
case "--keys": MainActor.assumeIsolated { runKeysTest(app: CommandLine.arguments.dropFirst(2).first) }
case "--render": MainActor.assumeIsolated { renderReviewImages(to: CommandLine.arguments[2], resources: CommandLine.arguments[3]) }
case "--icon": MainActor.assumeIsolated { writeIcon(to: CommandLine.arguments[2]) }
case "--strings": MainActor.assumeIsolated { checkStrings(in: CommandLine.arguments[2]) }
default: MainActor.assumeIsolated { runLiveTest() }
}
