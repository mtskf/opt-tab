// Usage:
//   LiveTest                 drive the core against its own fixture windows
//   LiveTest --render <dir> <Resources folder>  draw the interface with made-up titles into PNG files
// The fixture never activates, so it does not take focus from the app in use.
import AppKit

switch CommandLine.arguments.dropFirst().first {
case "--fixture": MainActor.assumeIsolated { runFixture() }
case "--render": MainActor.assumeIsolated { renderReviewImages(to: CommandLine.arguments[2], resources: CommandLine.arguments[3]) }
default: MainActor.assumeIsolated { runLiveTest() }
}
