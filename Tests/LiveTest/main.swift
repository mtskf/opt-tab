// Usage:
//   LiveTest                 drive the core against its own fixture windows
//   LiveTest --render <dir>  draw the panel with made-up titles into PNG files
// The fixture never activates, so it does not take focus from the app in use.
import AppKit
import OptTabCore

switch CommandLine.arguments.dropFirst().first {
case "--fixture": MainActor.assumeIsolated { runFixture() }
case "--render": MainActor.assumeIsolated { renderPanel(to: CommandLine.arguments[2]) }
default: MainActor.assumeIsolated { runLiveTest() }
}
