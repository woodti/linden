import LindenCore
import SwiftUI

struct MapCanvas: NSViewRepresentable {
  let editor: Editor
  func makeNSView(context: Context) -> Board { Board(editor) }
  func updateNSView(_ view: Board, context: Context) {}
}

@MainActor final class Board: NSView, NSTextFieldDelegate {
  let editor: Editor
  var diagram: Diagram
  private var scale: CGFloat = 1
  private var origin = CGPoint.zero
  private var autoFit = true
  private var hover: UUID?
  private var start: CGPoint?
  private var dragged: UUID?
  private var target: UUID?
  private var cursorPoint: CGPoint?
  private var field: NSTextField?
  var isInteracting: Bool { field != nil || start != nil || window?.attachedSheet != nil }
  private var initialName = ""
  private var justAdded = false
  private var tracking: NSTrackingArea?
  override var acceptsFirstResponder: Bool { true }
  override var isFlipped: Bool { true }
  override var isOpaque: Bool { true }

  init(_ editor: Editor) {
    self.editor = editor
    diagram = Diagram(editor.map, measure: Ink.measure)
    super.init(frame: .zero)
    editor.board = self
    setAccessibilityRole(.group)
    setAccessibilityLabel(localized("思维导图画布"))
  }
  required init?(coder: NSCoder) { fatalError() }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil {
      Task { @MainActor in
        self.window?.makeFirstResponder(self)
        self.fit()
      }
    }
  }

  override func setFrameSize(_ size: NSSize) {
    let old = frame.size
    super.setFrameSize(size)
    guard size.width > 0, size.height > 0 else { return }
    if autoFit {
      fit()
    } else {
      origin.x += (size.width - old.width) / 2
      origin.y += (size.height - old.height) / 2
    }
    positionField()
  }

  override func updateTrackingAreas() {
    if let tracking { removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
      owner: self)
    tracking = area
    addTrackingArea(area)
    super.updateTrackingAreas()
  }

  private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
  private func world(_ p: CGPoint) -> CGPoint {
    CGPoint(x: (p.x - origin.x) / scale, y: (p.y - origin.y) / scale)
  }
  private func screen(_ rect: CGRect) -> CGRect {
    CGRect(
      x: origin.x + rect.minX * scale, y: origin.y + rect.minY * scale, width: rect.width * scale,
      height: rect.height * scale)
  }
  private func hit(_ p: CGPoint) -> Placement? {
    let w = world(p)
    return diagram.nodes.first {
      $0.rect.insetBy(dx: -5, dy: -4).contains(w)
        || (!$0.topic.children.isEmpty && $0.disclosure.insetBy(dx: -2, dy: -2).contains(w))
    }
  }

  func reload(fit reset: Bool, takeFocus: Bool = true) {
    diagram = Diagram(editor.map, measure: Ink.measure)
    hover = nil
    if reset || autoFit { fit() }
    focusSelection(takeFocus: takeFocus)
  }

  private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY - 10) }
  private func updateZoom() {
    needsDisplay = true
    let percent = Int((scale * 100).rounded())
    Task { @MainActor [weak self] in self?.editor.zoom = percent }
  }
  func fit() {
    guard bounds.width > 100, bounds.height > 130 else { return }
    autoFit = true
    scale = max(
      0.08,
      min(
        1.25, (bounds.width - 60) / diagram.bounds.width,
        (bounds.height - 114) / diagram.bounds.height))
    origin = CGPoint(
      x: center.x - diagram.bounds.midX * scale, y: center.y - diagram.bounds.midY * scale)
    updateZoom()
  }
  func zoom(_ multiplier: CGFloat, at anchor: CGPoint? = nil) {
    finishEditing()
    autoFit = false
    let p = anchor ?? center
    let logical = world(p)
    scale = max(0.08, min(4, scale * multiplier))
    origin = CGPoint(x: p.x - logical.x * scale, y: p.y - logical.y * scale)
    updateZoom()
  }
  func focusSelection(takeFocus: Bool = true) {
    guard let node = diagram.frames[editor.selected] else { return }
    if takeFocus { window?.makeFirstResponder(self) }
    let box = screen(node.rect)
    if !bounds.insetBy(dx: 15, dy: 35).contains(box) {
      origin.x += center.x - box.midX
      origin.y += center.y - box.midY
    }
    needsDisplay = true
  }
  func render(pdf: Bool) -> Data? { ExportView(diagram).data(pdf: pdf) }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.textBackgroundColor.setFill()
    dirtyRect.fill()
    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    context.translateBy(x: origin.x, y: origin.y)
    context.scaleBy(x: scale, y: scale)
    let viewport = CGRect(
      origin: world(dirtyRect.origin),
      size: CGSize(width: dirtyRect.width / scale, height: dirtyRect.height / scale))
    Ink.draw(diagram, selected: editor.selected, hover: hover, target: target, visible: viewport)
    if let p = cursorPoint, let dragged, let node = diagram.frames[dragged] {
      let path = NSBezierPath()
      path.lineWidth = 2
      path.move(to: CGPoint(x: node.rect.midX, y: node.rect.midY))
      path.line(to: world(p))
      NSColor.controlAccentColor.setStroke()
      path.stroke()
    }
    context.restoreGState()
  }

  override func mouseMoved(with event: NSEvent) {
    let next = hit(point(event))?.id
    if next != hover {
      hover = next
      needsDisplay = true
    }
  }
  override func mouseExited(with event: NSEvent) {
    hover = nil
    needsDisplay = true
  }
  override func mouseDown(with event: NSEvent) {
    finishEditing()
    window?.makeFirstResponder(self)
    let p = point(event)
    start = p
    dragged = nil
    if let item = hit(p) {
      if !item.topic.children.isEmpty, item.disclosure.contains(world(p)) {
        editor.apply(.fold(item.id))
        start = nil
      } else {
        editor.select(item.id)
        if event.clickCount >= 2 {
          beginEditing()
          start = nil
        } else {
          dragged = item.id
        }
      }
    } else {
      NSCursor.closedHand.set()
    }
  }
  override func mouseDragged(with event: NSEvent) {
    guard let start else { return }
    let p = point(event)
    if let dragged {
      guard dragged != editor.map.id, hypot(p.x - start.x, p.y - start.y) > 5 else { return }
      cursorPoint = p
      target = hit(p)?.id
      if target == dragged { target = nil }
    } else {
      autoFit = false
      origin.x += p.x - start.x
      origin.y += p.y - start.y
      self.start = p
    }
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) {
    if let dragged, let target { editor.apply(.move(dragged, into: target)) }
    start = nil
    dragged = nil
    target = nil
    cursorPoint = nil
    NSCursor.arrow.set()
    needsDisplay = true
  }
  override func magnify(with event: NSEvent) { zoom(1 + event.magnification, at: point(event)) }
  override func scrollWheel(with event: NSEvent) {
    if event.modifierFlags.contains(.command) || !event.hasPreciseScrollingDeltas {
      zoom(pow(1.05, event.scrollingDeltaY), at: point(event))
    } else {
      finishEditing()
      autoFit = false
      origin.x += event.scrollingDeltaX
      origin.y += event.scrollingDeltaY
      needsDisplay = true
    }
  }

  private func positionField() {
    guard let field, let item = diagram.frames[editor.selected] else { return }
    let r = screen(item.rect)
    let width = max(60, min(bounds.width - 20, max(210, r.width + 20)))
    let height = max(34, field.intrinsicContentSize.height + 6)
    field.frame = CGRect(
      x: max(10, min(bounds.width - width - 10, r.midX - width / 2)),
      y: max(0, min(bounds.height - height, r.midY - height / 2)), width: width, height: height)
  }

  func beginEditing(new: Bool = false, seed: String? = nil) {
    guard field == nil, let item = diagram.frames[editor.selected] else { return }
    focusSelection()
    justAdded = new
    initialName = item.topic.title
    let input = NSTextField(string: seed ?? initialName)
    input.font = .systemFont(
      ofSize: max(15, min(24, Ink.font(item.depth).pointSize * scale)), weight: .medium)
    input.alignment = .center
    input.isBezeled = true
    input.bezelStyle = .roundedBezel
    input.usesSingleLineMode = true
    input.allowsWritingTools = true
    input.allowsWritingToolsAffordance = true
    input.delegate = self
    field = input
    positionField()
    addSubview(input)
    window?.makeFirstResponder(input)
    input.currentEditor()?.selectAll(nil)
    if let seed {
      input.currentEditor()?.selectedRange = NSRange(location: seed.utf16.count, length: 0)
    }
  }
  func writeTitle() {
    guard NSWritingToolsCoordinator.isWritingToolsAvailable else {
      NSSound.beep()
      return
    }
    beginEditing()
    guard let input = field, let window else { return }
    if input.currentEditor() == nil { window.makeFirstResponder(input) }
    guard let text = input.currentEditor() as? NSTextView else { return }
    if text.selectedRange().length == 0 { text.selectAll(nil) }
    text.showWritingTools(nil)
  }

  func finishEditing(cancel: Bool = false) {
    guard let input = field else { return }
    field = nil
    let name = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    input.delegate = nil
    input.removeFromSuperview()
    if !cancel && !name.isEmpty && name != initialName {
      editor.apply(.rename(editor.selected, name), record: !justAdded)
    }
    needsDisplay = true
  }
  func controlTextDidEndEditing(_ obj: Notification) { finishEditing() }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    let tab = selector == #selector(NSResponder.insertTab(_:))
    let cancel = selector == #selector(NSResponder.cancelOperation(_:))
    guard tab || cancel || selector == #selector(NSResponder.insertNewline(_:)) else {
      return false
    }
    finishEditing(cancel: cancel)
    window?.makeFirstResponder(self)
    if tab { editor.add() }
    return true
  }

  override func keyDown(with event: NSEvent) {
    let id = editor.selected
    switch event.keyCode {
    case 48:
      if event.modifierFlags.contains(.shift) {
        if let p = editor.map.parent(of: id), let grandparent = editor.map.parent(of: p.id) {
          editor.apply(.move(id, into: grandparent.id))
        }
      } else {
        editor.add()
      }
    case 36, 76: editor.add(sibling: true)
    case 51, 117: if editor.canRemove { editor.apply(.remove(id)) }
    case 49: editor.apply(.fold(id))
    case 120: beginEditing()
    case 53: editor.select(editor.map.id)
    case 123...126: navigate(event.keyCode)
    default:
      if event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
        let value = event.characters, value.first?.isLetter == true || value.first?.isNumber == true
      {
        beginEditing(seed: value)
      } else {
        super.keyDown(with: event)
      }
    }
  }

  private func navigate(_ code: UInt16) {
    guard let from = diagram.frames[editor.selected] else { return }
    var best: (CGFloat, UUID)?
    for node in diagram.nodes where node.id != from.id {
      let dx = node.rect.midX - from.rect.midX
      let dy = node.rect.midY - from.rect.midY
      let distance = code == 123 ? -dx : code == 124 ? dx : code == 125 ? dy : -dy
      let cross = code < 125 ? abs(dy) : abs(dx)
      guard distance > 5, cross < distance * 2 else { continue }
      let score = distance + cross * 2.5
      if score < (best?.0 ?? .infinity) { best = (score, node.id) }
    }
    if let best { editor.select(best.1) }
  }

  private let branchType = NSPasteboard.PasteboardType("app.woodti.linden.branch-json")
  @objc func copy(_ sender: Any?) { copyBranch(to: .general) }
  func copyBranch(to paste: NSPasteboard) {
    paste.clearContents()
    paste.setString(editor.current.markdown(), forType: .string)
    if let data = try? JSONEncoder().encode(MindMap(editor.current)) {
      paste.setData(data, forType: branchType)
    }
  }
  @objc func cut(_ sender: Any?) {
    guard editor.canRemove else { return }
    copy(sender)
    editor.apply(.remove(editor.selected))
  }
  @objc func paste(_ sender: Any?) { pasteBranch(from: .general) }
  func pasteBranch(from paste: NSPasteboard) {
    if let data = paste.data(forType: branchType), data.count <= 8_388_608,
      let map = try? JSONDecoder().decode(MindMap.self, from: data),
      (try? map.validate()) != nil
    {
      editor.apply(.insert(editor.selected, [map.root.copyTree()]))
      return
    }
    guard let text = paste.string(forType: .string) else { return }
    do { editor.apply(.insert(editor.selected, try Topic.parseOutline(text))) } catch {
      editor.error = error.localizedDescription
    }
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    guard let item = hit(point(event)) else { return nil }
    editor.select(item.id)
    let menu = NSMenu()
    for (i, title) in [
      localized("编辑主题"), localized("添加子主题"), localized("添加同级主题"),
      item.topic.folded ? localized("展开分支") : localized("折叠分支"), localized("智能拓展…"),
      localized("复制分支"), localized("删除分支"),
    ].enumerated() {
      if i == 3 && item.topic.children.isEmpty || (i == 6 || i == 2) && !editor.canRemove {
        continue
      }
      if i == 4 || i == 6 { menu.addItem(.separator()) }
      if i == 4 && NSWritingToolsCoordinator.isWritingToolsAvailable {
        let writing = menu.addItem(
          withTitle: localized("写作工具…"), action: #selector(contextAction(_:)), keyEquivalent: "")
        writing.tag = 7
        writing.target = self
      }
      let action = menu.addItem(
        withTitle: title, action: #selector(contextAction(_:)), keyEquivalent: "")
      action.target = self
      action.tag = i
    }
    return menu
  }
  @objc private func contextAction(_ item: NSMenuItem) {
    switch item.tag {
    case 0: beginEditing()
    case 1: editor.add()
    case 2: editor.add(sibling: true)
    case 3: editor.apply(.fold(editor.selected))
    case 4: editor.show(.ideas)
    case 5: copy(nil)
    case 7: writeTitle()
    default: editor.apply(.remove(editor.selected))
    }
  }
}
