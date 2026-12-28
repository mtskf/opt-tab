// Usage:
//   LiveTest                 drive the core against its own fixture windows
//   LiveTest --full-screen   switch to and from a full screen window; takes over the screen for 20 s
//   LiveTest --icon <iconset folder>            write the app icon, for the build script
//   LiveTest --strings <OptTab.app>             check the translations in a built app
//   LiveTest --render <dir> <Resources folder>  draw the interface with made-up titles into PNG files
// Only --full-screen takes focus from the app in use; the other fixture never activates.
import AppKit

switch CommandLine.arguments.dropFirst().first {
case "--fixture": MainActor.assumeIsolated { runFixture() }
case "--full-screen-fixture": MainActor.assumeIsolated { runFullScreenFixture() }
case "--full-screen": MainActor.assumeIsolated { runFullScreenTest() }
case "--plain-fixture": MainActor.assumeIsolated { runPlainFixture(name: CommandLine.arguments[2], count: Int(CommandLine.arguments[3])!) }
case "--spaces": MainActor.assumeIsolated {
    let a = CommandLine.arguments
    runSpacesExperiment(a: pid_t(a[2])!, b: pid_t(a[3])!, method: a[4], interval: Double(a[5])!, rounds: Int(a[6])!, recent: a[7] == "1")
}
case "--render": MainActor.assumeIsolated { renderReviewImages(to: CommandLine.arguments[2], resources: CommandLine.arguments[3]) }
case "--icon": MainActor.assumeIsolated { writeIcon(to: CommandLine.arguments[2]) }
case "--strings": MainActor.assumeIsolated { checkStrings(in: CommandLine.arguments[2]) }
default: MainActor.assumeIsolated { runLiveTest() }
}
