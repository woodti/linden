import AppKit
import LindenCore
import Testing

@testable import Linden

@MainActor @Test func boardInteraction() throws {
  _ = NSApplication.shared
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let storage = folder.appendingPathComponent("Library.json")
  defer { try? FileManager.default.removeItem(at: folder) }
  let editor = Editor(storage: storage)
  let board = Board(editor)
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
    styleMask: [.titled, .resizable], backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  window.contentView = board
  window.makeKeyAndOrderFront(nil)
  window.makeFirstResponder(board)
  defer { window.close() }
  func key(_ code: UInt16, _ text: String) throws {
    let event = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: text,
        charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
    window.sendEvent(event)
  }
  let original = editor.map
  try key(48, "\t")
  #expect(editor.map.root.count == original.root.count + 1)
  let input = try #require(window.firstResponder as? NSTextView)
  input.insertText("新行程", replacementRange: input.selectedRange())
  try key(36, "\r")
  #expect(editor.current.title == "新行程")
  #expect(window.firstResponder === board)
  editor.undo()
  #expect(editor.map == original)
  editor.undo(redo: true)
  #expect(editor.current.title == "新行程")
  try key(36, "\r")
  #expect(editor.map.root.count == original.root.count + 2)
  try key(53, "\u{1B}")
  try key(51, "\u{7f}")
  #expect(editor.map.root.count == original.root.count + 1)
  editor.undo()
  editor.undo()
  editor.undo()
  #expect(editor.map == original)
  editor.save()
  #expect(try Library.read(storage).maps == [original])
  let paste = NSPasteboard.withUniqueName()
  defer { paste.releaseGlobally() }
  let source = original.root.children[0]
  editor.select(source.id)
  board.copyBranch(to: paste)
  editor.select(original.id)
  board.pasteBranch(from: paste)
  #expect(editor.current.id != source.id)
  #expect(editor.current.symbol == source.symbol)
  #expect(editor.current.markdown() == source.markdown())
  editor.undo()
  #expect(editor.map == original)
  let png = try #require(board.render(pdf: false))
  let image = try #require(NSBitmapImageRep(data: png))
  #expect(image.pixelsWide > 1000)
  let pixel = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2))
  #expect(pixel.alphaComponent == 1)
  let pdf = try #require(board.render(pdf: true))
  #expect(pdf.starts(with: Data("%PDF".utf8)))
  #expect(pdf.count > 5000)
}

@MainActor @Test func failedLoadDoesNotOverwriteOriginal() throws {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let bytes = Data("invalid json".utf8)
  try bytes.write(to: url)
  defer { try? FileManager.default.removeItem(at: url) }
  let editor = Editor(storage: url)
  #expect(editor.error != nil)
  editor.newMap()
  editor.save()
  #expect(try Data(contentsOf: url) == bytes)
}

@MainActor @Test func duplicateAndDelete() throws {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: url) }
  let editor = Editor(storage: url)
  let original = editor.map
  editor.newMap(original.duplicate())
  #expect(editor.map.id != original.id)
  let copy = editor.map
  editor.delete(copy.id)
  #expect(editor.map == original)
  editor.undo()
  #expect(editor.map == copy)
  editor.save()
  #expect(try Library.read(url).maps.count == 2)
}

@Test func serviceMigration() throws {
  let suite = "LindenTests." + UUID().uuidString
  let settings = try #require(UserDefaults(suiteName: suite))
  defer { settings.removePersistentDomain(forName: suite) }
  settings.set("deepseek", forKey: "provider")
  settings.set("deepseek-v4-pro", forKey: "deepseekModel")
  ServiceSettings.migrate(settings)
  #expect(settings.string(forKey: "provider") == "compatible")
  #expect(settings.string(forKey: "chatBase") == "https://api.deepseek.com")
  #expect(settings.string(forKey: "chatModel") == "deepseek-v4-pro")
  settings.set("https://example.org/v1", forKey: "chatBase")
  ServiceSettings.migrate(settings)
  #expect(settings.string(forKey: "chatBase") == "https://example.org/v1")
}
