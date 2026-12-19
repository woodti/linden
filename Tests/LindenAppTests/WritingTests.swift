import AppKit
import SwiftUI
import Testing

@testable import Linden

@MainActor @Test func draftEditing() throws {
  _ = NSApplication.shared
  let target = WritingTarget()
  var draft = "散步"
  let hosting = NSHostingView(
    rootView: DraftEditor(
      text: Binding(get: { draft }, set: { draft = $0 }), target: target, editable: true))
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 460, height: 180), styleMask: [.titled],
    backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  window.contentView = hosting
  defer { window.close() }
  hosting.layoutSubtreeIfNeeded()
  let editor = try #require(target.view)
  #expect(editor.writingToolsBehavior == .complete)
  #expect(editor.string == "散步")
  editor.insertText("阅读", replacementRange: NSRange(location: 0, length: 2))
  #expect(draft == "阅读")
}

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LINDEN_WINDOW_TEST"] == "1"))
func writingWindow() async throws {
  _ = NSApplication.shared
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: url) }
  let editor = Editor(storage: url)
  let controller = NSHostingController(rootView: Workspace(editor: editor))
  let window = NSWindow(contentViewController: controller)
  window.title = "林登窗口验证"
  window.isReleasedWhenClosed = false
  window.setContentSize(NSSize(width: 1220, height: 720))
  window.center()
  window.makeKeyAndOrderFront(nil)
  defer { window.close() }
  let output = FileManager.default.temporaryDirectory.appendingPathComponent(
    "linden-" + UUID().uuidString)
  try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
  print("UI snapshots", output.path)
  func capture(_ name: String, of targetWindow: NSWindow) async throws {
    try await Task.sleep(for: .milliseconds(1000))
    let shot = Process()
    shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = [
      "-x", "-l", String(targetWindow.windowNumber),
      output.appendingPathComponent(name + ".png").path,
    ]
    try shot.run()
    shot.waitUntilExit()
    #expect(shot.terminationStatus == 0)
  }
  try await capture("full", of: window)
  window.setContentSize(NSSize(width: 720, height: 490))
  try await Task.sleep(for: .milliseconds(600))
  editor.show(.ideas)
  try await capture("small", of: window)
  let panel = try #require(window.attachedSheet)
  func findText(_ view: NSView) -> NSTextView? {
    if let text = view as? NSTextView { return text }
    for child in view.subviews { if let found = findText(child) { return found } }
    return nil
  }
  let content = try #require(panel.contentView)
  let text = try #require(findText(content))
  let target = WritingTarget()
  target.view = text
  text.insertText("整理旅行计划", replacementRange: NSRange(location: 0, length: 0))
  guard NSWritingToolsCoordinator.isWritingToolsAvailable else { return }
  let before = Set(NSApp.windows.filter(\.isVisible).map(\.windowNumber))
  target.show()
  try await Task.sleep(for: .milliseconds(1300))
  #expect(panel.firstResponder === text || text.isWritingToolsActive)
  let popover = try #require(
    NSApp.windows.first { $0.isVisible && !before.contains($0.windowNumber) })
  try await capture("writing", of: popover)
  editor.panel = nil
}
