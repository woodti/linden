import AppKit
import Sparkle

// Run only from the disposable probe bundle assembled by check-update.sh.
@MainActor final class Observer: NSObject, SPUUpdaterDelegate {
  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    print("Sparkle accepted update", item.versionString)
    exit(item.versionString == CommandLine.arguments[1] ? 0 : 2)
  }
  func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
    print("No eligible update", error.localizedDescription)
    exit(3)
  }
  func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
    print("Sparkle aborted", error as NSError)
    exit(4)
  }
}
let app = NSApplication.shared
let observer = Observer()
let controller = SPUStandardUpdaterController(
  startingUpdater: false, updaterDelegate: observer, userDriverDelegate: nil)
try controller.updater.start()
controller.updater.checkForUpdateInformation()
DispatchQueue.main.asyncAfter(deadline: .now() + 35) {
  print("Probe timed out")
  exit(5)
}
app.run()
