import LindenCore
import SwiftUI

@MainActor final class WritingTarget {
  weak var view: NSTextView?
  func show() {
    guard let view, let window = view.window, NSWritingToolsCoordinator.isWritingToolsAvailable,
      window.makeFirstResponder(view)
    else {
      NSSound.beep()
      return
    }
    if view.selectedRange().length == 0 && !view.string.isEmpty { view.selectAll(nil) }
    view.showWritingTools(nil)
  }
}

struct DraftEditor: NSViewRepresentable {
  @Binding var text: String
  let target: WritingTarget
  let editable: Bool

  final class Coordinator: NSObject, NSTextViewDelegate {
    var binding: Binding<String>
    init(_ binding: Binding<String>) { self.binding = binding }
    func textDidChange(_ notification: Notification) {
      if let editor = notification.object as? NSTextView { binding.wrappedValue = editor.string }
    }
    func textViewWritingToolsDidEnd(_ textView: NSTextView) {
      binding.wrappedValue = textView.string
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($text) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    let editor = scroll.documentView as! NSTextView
    editor.isRichText = false
    editor.allowsUndo = true
    editor.writingToolsBehavior = .complete
    editor.font = .systemFont(ofSize: NSFont.systemFontSize)
    editor.textContainerInset = NSSize(width: 6, height: 8)
    editor.setAccessibilityLabel(localized("子主题大纲"))
    editor.delegate = context.coordinator
    target.view = editor
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let editor = scroll.documentView as? NSTextView else { return }
    context.coordinator.binding = $text
    editor.isEditable = editable
    if editor.string != text && !editor.hasMarkedText() && !editor.isWritingToolsActive {
      editor.string = text
      editor.undoManager?.removeAllActions(withTarget: editor)
    }
  }
}
