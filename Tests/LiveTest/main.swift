// Usage:
//   LiveTest                 drive the core against its own fixture windows
//   LiveTest --icon <iconset folder>            write the app icon, for the build script
//   LiveTest --strings <OptTab.app>             check the translations in a built app
//   LiveTest --render <dir> <Resources folder>  draw the interface with made-up titles into PNG files
// The fixture never activates, so it does not take focus from the app in use.
import AppKit

switch CommandLine.arguments.dropFirst().first {
case "--fixture": MainActor.assumeIsolated { runFixture() }
case "--render": MainActor.assumeIsolated { renderReviewImages(to: CommandLine.arguments[2], resources: CommandLine.arguments[3]) }
case "--icon": MainActor.assumeIsolated { writeIcon(to: CommandLine.arguments[2]) }
case "--strings": MainActor.assumeIsolated { checkStrings(in: CommandLine.arguments[2]) }
default: MainActor.assumeIsolated { runLiveTest() }
}
