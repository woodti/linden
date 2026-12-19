import AppKit
import LindenCore
import SwiftTerm
import Testing

@testable import Linden

@MainActor @Test func agentTerminalInteractiveInput() async throws {
  _ = NSApplication.shared
  let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let script = dir.appending(path: "test agent")
  let fixture = """
    #!/bin/sh
    test -t 0 && test -t 1 || exit 5
    echo "Terminal ready"
    read -r input
    printf '%s' "$input" > result
    """
  try fixture.write(to: script, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
  let session = AgentSession(executable: script, folder: dir)
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 760, height: 340),
    styleMask: .titled, backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  window.contentView = session.view
  defer {
    session.stop()
    window.close()
  }
  session.start()
  for _ in 0..<100 {
    if String(decoding: session.view.getBufferAsData(), as: UTF8.self).contains("Terminal ready") {
      break
    }
    try await Task.sleep(for: .milliseconds(40))
  }
  #expect(
    String(decoding: session.view.getBufferAsData(), as: UTF8.self).contains("Terminal ready"))
  session.insertInstructions()
  try await Task.sleep(for: .milliseconds(120))
  let result = dir.appending(path: "result")
  #expect(!FileManager.default.fileExists(atPath: result.path))
  session.view.send(txt: "Weekend\r")
  for _ in 0..<100 {
    if !session.running { break }
    try await Task.sleep(for: .milliseconds(40))
  }
  let input = try String(contentsOf: result, encoding: .utf8)
  #expect(input.contains("linden live read") && input.contains("--if-revision"))
  #expect(input.hasSuffix("Weekend"))
  #expect(!session.running)
}

@MainActor @Test func liveUpdatePreservesTerminalFocus() throws {
  _ = NSApplication.shared
  let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: dir) }
  let editor = Editor(storage: dir.appending(path: "Library.json"))
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 760, height: 640),
    styleMask: .titled, backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  defer { window.close() }
  let board = Board(editor)
  board.frame = NSRect(x: 0, y: 320, width: 720, height: 320)
  window.contentView?.addSubview(board)
  let terminal = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 720, height: 300))
  window.contentView?.addSubview(terminal)
  #expect(window.makeFirstResponder(terminal))
  let state = try editor.performLive(.init(.read))
  let batch = Data(#"[{"op":"add","parent":"root","title":"Weekend"}]"#.utf8)
  _ = try editor.performLive(.init(.apply, revision: state.revision, patch: batch))
  #expect(window.firstResponder === terminal)
}
