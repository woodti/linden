import AppKit
import LindenCore
import Testing

@testable import Linden

private let twoSteps = Data(
  """
  [{"op":"add","parent":"selected","alias":"branch","title":"Walk"},
   {"op":"add","parent":"branch","title":"Sunrise"}]
  """.utf8)

@MainActor @Test func liveBatchSharesCanvasAndHistory() throws {
  _ = NSApplication.shared
  let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  let file = dir.appending(path: "Library.json")
  defer { try? FileManager.default.removeItem(at: dir) }
  let editor = Editor(storage: file)
  let board = Board(editor)
  editor.select(editor.map.root.children[0].id)
  let before = try editor.performLive(.init(.read))
  let after = try editor.performLive(.init(.apply, revision: before.revision, patch: twoSteps))
  #expect(after.map.id == before.map.id)
  #expect(after.selected == before.selected)
  #expect(after.map.root.count == before.map.root.count + 2)
  #expect(after.canUndoLive && !after.canRedoLive)
  let inserted = try #require(after.map.root.find(after.selected)?.children.last?.children.first)
  #expect(board.diagram.frames[inserted.id] != nil)
  #expect(try Library.read(file).maps == [after.map])
  #expect(!editor.dirty)
  #expect(throws: LiveError.conflict) {
    try editor.performLive(.init(.apply, revision: before.revision, patch: twoSteps))
  }
  editor.undo()
  #expect(editor.map == before.map)
  #expect(!editor.canUndo && editor.canRedo)
  #expect(board.diagram.frames[inserted.id] == nil)
  let reverted = try editor.performLive(.init(.read))
  let redone = try editor.performLive(.init(.redo, revision: reverted.revision))
  #expect(redone.map == after.map)
  let undone = try editor.performLive(.init(.undo, revision: redone.revision))
  #expect(undone.map == before.map)
  #expect(try Library.read(file).maps == [before.map])
  editor.undo(redo: true)
  #expect(editor.map == after.map)
  editor.apply(.rename(editor.selected, "User edit"))
  let manual = try editor.performLive(.init(.read))
  #expect(!manual.canUndoLive)
  #expect(throws: LiveError.noLiveEdit) {
    try editor.performLive(.init(.undo, revision: manual.revision))
  }
  #expect(editor.current.title == "User edit")
  editor.save()
}

@MainActor @Test func liveConflictsAndInvalidEditsAreAtomic() throws {
  let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: url) }
  let editor = Editor(storage: url)
  let state = try editor.performLive(.init(.read))
  let bad = Data(#"[{"op":"rename","id":"root","title":"Bad"},{"op":"remove","id":"root"}]"#.utf8)
  #expect(throws: LiveError.invalidPatch) {
    try editor.performLive(.init(.apply, revision: state.revision, patch: bad))
  }
  #expect(editor.map == state.map && !editor.canUndo && !editor.dirty)
  #expect(!FileManager.default.fileExists(atPath: url.path))
  let unchanged = try editor.performLive(
    .init(
      .apply, revision: state.revision,
      patch: Data(#"[{"op":"layout","oneSided":false}]"#.utf8)))
  #expect(unchanged.revision == state.revision && !editor.canUndo)
  editor.panel = .ideas
  #expect(throws: LiveError.busy) {
    try editor.performLive(.init(.apply, revision: state.revision, patch: twoSteps))
  }
  editor.panel = nil
  editor.select(editor.map.root.children[0].id)
  #expect(throws: LiveError.conflict) {
    try editor.performLive(.init(.apply, revision: state.revision, patch: twoSteps))
  }
  editor.newMap(MindMap(Topic("Other")))
  #expect(throws: LiveError.conflict) {
    try editor.performLive(.init(.apply, revision: state.revision, patch: twoSteps))
  }
  #expect(editor.map.root.count == 1)
  editor.save()
}

@MainActor @Test func liveSaveFailurePreservesHistory() throws {
  let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  try Data().write(to: file)
  let editor = Editor(storage: file.appending(path: "Library.json"))
  let initial = try editor.performLive(.init(.read))
  #expect(throws: LiveError.saveFailed) {
    try editor.performLive(.init(.apply, revision: initial.revision, patch: twoSteps))
  }
  #expect(editor.map == initial.map && !editor.canUndo && !editor.dirty)
}

@MainActor @Test func liveSocketSerializesWriters() async throws {
  let dir = URL(filePath: "/private/tmp/linden-" + UUID().uuidString)
  let socket = dir.appending(path: "live.sock")
  let editor = Editor(storage: dir.appending(path: "Library.json"))
  let source = try LiveChannel.listen(at: socket) { try editor.performLive($0) }
  defer {
    source.cancel()
    try? FileManager.default.removeItem(at: dir)
  }
  #expect(throws: LiveError.unavailable) {
    try LiveChannel.listen(at: socket) { try editor.performLive($0) }
  }
  let before = try await Task.detached { try LiveChannel.request(.init(.read), at: socket) }.value
  let write = LiveRequest(.apply, revision: before.revision, patch: twoSteps)
  let results = try await withThrowingTaskGroup(of: Bool.self) { group in
    for _ in 0..<2 {
      group.addTask {
        do {
          _ = try LiveChannel.request(write, at: socket)
          return true
        } catch LiveError.conflict { return false }
      }
    }
    var wins = 0
    for try await success in group { if success { wins += 1 } }
    return wins
  }
  #expect(results == 1)
  #expect(editor.map.root.count == before.map.root.count + 2)
}
