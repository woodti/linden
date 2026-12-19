import LindenCore
import SwiftUI
import UniformTypeIdentifiers

enum Panel: String, Identifiable {
  case search, ideas
  var id: String { rawValue }
}

@MainActor @Observable
final class Editor {
  let console = AgentConsole()
  func toggleConsole() {
    board?.finishEditing()
    console.visible.toggle()
  }
  private(set) var library: Library
  var selected: UUID {
    didSet { if oldValue != selected { liveRevision = UUID() } }
  }
  @ObservationIgnored private var liveRevision = UUID()
  var ideaDraft: (id: UUID, text: String)?
  var panel: Panel?
  var error: String?
  var dirty = false
  var zoom = 100
  var showStyle = false
  var pendingDeletion: MindMap?
  var revision = 0
  @ObservationIgnored weak var board: Board?
  @ObservationIgnored private var pending: Task<Void, Never>?
  @ObservationIgnored private var readOnly = false
  private let url: URL
  private struct Snapshot {
    let library: Library
    let selected: UUID
    let live: Bool
  }
  private var past = [Snapshot]()
  private var future = [Snapshot]()
  var canUndo: Bool { !past.isEmpty }
  var canRedo: Bool { !future.isEmpty }
  var index: Int { library.maps.firstIndex { $0.id == library.active }! }
  var map: MindMap { library.maps[index] }
  var current: Topic { map.root.find(selected) ?? map.root }
  var canRemove: Bool { selected != map.id }

  init(storage: URL? = nil) {
    let folder = URL.applicationSupportDirectory.appendingPathComponent("Linden")
    url = storage ?? folder.appendingPathComponent("Library.json")
    var initial = Library(.example)
    var failure: String?
    if FileManager.default.fileExists(atPath: url.path) {
      do { initial = try Library.read(url) } catch {
        failure = localized("原文件已保留。本次只能导出，无法自动保存。\n") + error.localizedDescription
      }
    }
    library = initial
    selected = initial.active
    error = failure
    readOnly = failure != nil
  }

  private func changed(fit: Bool = false, edit: Bool = false) {
    liveRevision = UUID()
    revision += 1
    board?.reload(fit: fit)
    if edit { board?.beginEditing(new: true) }
    dirty = true
    pending?.cancel()
    pending = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
      self?.save()
    }
  }

  func save() {
    guard dirty, !readOnly else { return }
    do {
      try library.save(url)
      dirty = false
    } catch { self.error = localized("保存失败，请导出备份。\n") + error.localizedDescription }
  }

  private func snapshot(live: Bool) -> Snapshot {
    Snapshot(library: library, selected: selected, live: live)
  }

  private func checkpoint(live: Bool = false) {
    past.append(snapshot(live: live))
    if past.count > 100 { past.removeFirst() }
    future.removeAll()
  }

  func undo(redo: Bool = false) {
    if let text = NSApp?.keyWindow?.firstResponder as? NSTextView {
      if redo { text.undoManager?.redo() } else { text.undoManager?.undo() }
      return
    }
    guard let state = redo ? future.last : past.last else { return }
    transferHistory(redo: redo, live: state.live)
    let reset = library.active != state.library.active
    library = state.library
    selected = state.selected
    changed(fit: reset)
  }

  private func transferHistory(redo: Bool, live: Bool) {
    let current = snapshot(live: live)
    if redo {
      future.removeLast()
      past.append(current)
    } else {
      past.removeLast()
      future.append(current)
    }
  }

  private func liveStep(redo: Bool) -> Snapshot? {
    guard let state = redo ? future.last : past.last, state.live,
      state.library.active == library.active
    else { return nil }
    return state
  }

  private var liveState: LiveState {
    LiveState(
      revision: liveRevision, map: map, selected: selected,
      canUndoLive: liveStep(redo: false) != nil, canRedoLive: liveStep(redo: true) != nil)
  }

  // All validation, persistence and publication are serialized with GUI edits.
  // A failed write leaves the current map, redo stack and pending autosave intact.
  func performLive(_ request: LiveRequest) throws -> LiveState {
    guard !readOnly else { throw LiveError.saveFailed }
    guard board?.isInteracting != true, panel == nil, !showStyle, pendingDeletion == nil,
      error == nil, NSApp?.modalWindow == nil
    else { throw LiveError.busy }
    if request.action == .read { return liveState }
    guard request.revision == liveRevision else { throw LiveError.conflict }
    var candidate = library
    var focus = selected
    let redo = request.action == .redo
    switch request.action {
    case .read: return liveState
    case .apply:
      guard let data = request.patch else { throw LiveError.invalidPatch }
      let next: MindMap
      do { next = try MapCommand.applying(data, to: map, selected: selected) } catch {
        throw LiveError.invalidPatch
      }
      guard next != map else { return liveState }
      candidate.maps[index] = next
      // Keep the current selection, or its closest visible ancestor after a fold.
      focus = next.id
      if let path = next.root.path(to: selected) {
        var topic = next.root
        for step in path {
          if topic.folded { break }
          topic = topic.children[step]
        }
        focus = topic.id
      }
    case .undo, .redo:
      guard let state = liveStep(redo: redo) else { throw LiveError.noLiveEdit }
      candidate = state.library
      focus = state.selected
    }
    do { try candidate.save(url) } catch { throw LiveError.saveFailed }
    if request.action == .apply {
      checkpoint(live: true)
    } else {
      transferHistory(redo: redo, live: true)
    }
    pending?.cancel()
    pending = nil
    library = candidate
    selected = focus
    dirty = false
    liveRevision = UUID()
    revision += 1
    board?.reload(fit: false, takeFocus: false)
    return liveState
  }

  func apply(_ patch: Patch, edit: Bool = false, fit: Bool = false, record: Bool = true) {
    board?.finishEditing()
    var next = map
    do {
      let focus = try next.apply(patch)
      if next != map {
        if record { checkpoint() }
        let position = index
        library.maps[position] = next
        selected = focus
        changed(fit: fit, edit: edit)
      } else {
        select(focus)
      }
    } catch { self.error = error.localizedDescription }
  }

  func open(_ id: UUID) {
    board?.finishEditing()
    guard library.maps.contains(where: { $0.id == id }) else { return }
    library.active = id
    selected = id
    changed(fit: true)
  }

  func select(_ id: UUID) {
    board?.finishEditing()
    selected = id
    board?.focusSelection()
  }

  func add(sibling: Bool = false) {
    board?.finishEditing()
    let parent = sibling ? map.parent(of: selected) : nil
    apply(
      .insert(
        parent?.id ?? selected, [Topic(localized("新主题"))], after: parent == nil ? nil : selected),
      edit: true)
  }

  func newMap(_ imported: MindMap? = nil) {
    board?.finishEditing()
    let next = imported ?? MindMap(Topic(localized("中心主题")))
    checkpoint()
    library.maps.insert(next, at: 0)
    library.active = next.id
    selected = next.id
    changed(fit: true, edit: imported == nil)
  }

  func delete(_ id: UUID) {
    board?.finishEditing()
    checkpoint()
    library.maps.removeAll { $0.id == id }
    if library.maps.isEmpty { library.maps = [MindMap(Topic(localized("中心主题")))] }
    if library.active == id {
      library.active = library.maps[0].id
      selected = library.active
    }
    changed(fit: true)
  }

  func show(_ mode: Panel) {
    board?.finishEditing()
    panel = mode
  }

  func importMap() {
    board?.finishEditing()
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.json, .plainText, UTType(filenameExtension: "md")!]
    guard picker.runModal() == .OK, let url = picker.url else { return }
    importMap(from: url)
  }

  func importMap(from url: URL) {
    do {
      var result = try MapFile.read(url)
      if library.maps.contains(where: { $0.id == result.id }) { result = result.duplicate() }
      newMap(result)
    } catch { self.error = error.localizedDescription }
  }

  func export(_ ext: String) {
    board?.finishEditing()
    let picker = NSSavePanel()
    picker.allowedContentTypes = [UTType(filenameExtension: ext)!]
    picker.nameFieldStringValue =
      String(map.root.title.prefix(60)).replacingOccurrences(of: "/", with: "-") + "." + ext
    guard picker.runModal() == .OK, let url = picker.url else { return }
    do {
      let data: Data
      switch ext {
      case "json":
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        data = try encoder.encode(map)
      case "md": data = Data(map.root.markdown().utf8)
      default:
        guard let output = board?.render(pdf: ext == "pdf") else {
          self.error = localized("图像过大，请折叠部分分支或导出 PDF。")
          return
        }
        data = output
      }
      try data.write(to: url, options: .atomic)
    } catch { self.error = error.localizedDescription }
  }
}
