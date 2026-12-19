import LindenCore
import SwiftUI

#if canImport(Sparkle)
  import Sparkle
#endif

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  weak var editor: Editor?
  private var liveSource: DispatchSourceRead?

  func attach(_ editor: Editor) {
    self.editor = editor
    guard liveSource == nil else { return }
    do {
      liveSource = try LiveChannel.listen { [weak self] request in
        guard let editor = self?.editor else { throw LiveError.unavailable }
        return try editor.performLive(request)
      }
    } catch {
      NSLog("Linden live CLI unavailable. Another instance may already be running.")
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    editor?.console.stopAll()
    liveSource?.cancel()
  }
  #if canImport(Sparkle)
    let updater = SPUStandardUpdaterController(
      startingUpdater: Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil,
      updaterDelegate: nil, userDriverDelegate: nil)
  #endif
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    editor?.board?.finishEditing()
    editor?.save()
    guard editor?.dirty == true else { return .terminateNow }
    let alert = NSAlert()
    alert.messageText = localized("有修改未能保存")
    alert.informativeText = localized("返回应用导出 JSON 备份，或放弃未保存的修改。")
    alert.addButton(withTitle: localized("返回"))
    alert.addButton(withTitle: localized("放弃修改并退出"))
    return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
  }
}

@main struct LindenApp: App {
  init() { ServiceSettings.migrate(.standard) }
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @ViewState private var editor = Editor()
  var body: some Scene {
    Window(localized("林登思维导图"), id: "map") {
      Workspace(editor: editor)
        .frame(minWidth: 670, minHeight: 470)
        .onAppear { delegate.attach(editor) }
        .onOpenURL { url in
          if url.isFileURL { editor.importMap(from: url) }
        }
    }
    .defaultSize(width: 1220, height: 790)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button(localized("新建导图")) { editor.newMap() }.keyboardShortcut("n")
        Button(localized("导入大纲或导图…")) { editor.importMap() }.keyboardShortcut("o")
        Button(localized("保存")) {
          editor.board?.finishEditing()
          editor.save()
        }.keyboardShortcut("s")
        ExportMenu(editor: editor)
      }
      CommandGroup(replacing: .undoRedo) {
        Button(localized("撤销")) { editor.undo() }.keyboardShortcut("z")
        Button(localized("重做")) { editor.undo(redo: true) }.keyboardShortcut(
          "z", modifiers: [.command, .shift])
      }
      CommandGroup(after: .appInfo) {
        #if canImport(Sparkle)
          Button(localized("检查更新…")) { delegate.updater.checkForUpdates(nil) }
        #else
          Button(localized("查看更新方式…")) {
            editor.error = localized("当前为本地版本，尚未连接更新源。新版可通过安装包覆盖安装，导图库会保留。")
          }
        #endif
      }
      CommandGroup(after: .toolbar) {
        Button(localized("显示或收起 AI 终端")) { editor.toggleConsole() }
          .keyboardShortcut("t", modifiers: [.command, .shift])
      }
      CommandMenu(localized("主题")) {
        Button(localized("编辑主题")) { editor.board?.beginEditing() }.keyboardShortcut(.return)
        Button(localized("新增子主题")) { editor.add() }.keyboardShortcut("j")
        Button(localized("新增同级主题")) { editor.add(sibling: true) }.keyboardShortcut(
          "j", modifiers: [.shift, .command])
        Button(localized("折叠或展开")) { editor.apply(.fold(editor.selected)) }.keyboardShortcut("b")
        Button(localized("上移分支")) { editor.apply(.reorder(editor.selected, by: -1)) }
          .keyboardShortcut(
            .upArrow, modifiers: [.option, .command])
        Button(localized("下移分支")) { editor.apply(.reorder(editor.selected, by: 1)) }
          .keyboardShortcut(
            .downArrow, modifiers: [.option, .command])
        Divider()
        Button(localized("查找主题与命令…")) { editor.show(.search) }.keyboardShortcut("k")
        Button(localized("查找主题…")) { editor.show(.search) }.keyboardShortcut("f")
        Button(localized("写作工具…")) {
          if let board = editor.board, let window = NSApp.keyWindow {
            if window == board.window {
              board.writeTitle()
            } else if window.sheetParent == board.window,
              let text = window.firstResponder as? NSTextView
            {
              text.showWritingTools(nil)
            }
          }
        }.keyboardShortcut("w", modifiers: [.command, .option, .shift])
          .disabled(!NSWritingToolsCoordinator.isWritingToolsAvailable)
        Button(localized("智能拓展…")) { editor.show(.ideas) }.keyboardShortcut(
          "i", modifiers: [.shift, .command])
        Divider()
        Button(localized("放大")) { editor.board?.zoom(1.2) }.keyboardShortcut("=")
        Button(localized("缩小")) { editor.board?.zoom(1 / 1.2) }.keyboardShortcut("-")
        Button(localized("适合窗口")) { editor.board?.fit() }.keyboardShortcut("0")
      }
      SidebarCommands()
      CommandGroup(replacing: .help) {
        Button(localized("反馈问题…")) {
          let picker = NSSavePanel()
          picker.nameFieldStringValue = localized("林登使用反馈.txt")
          guard picker.runModal() == .OK, let url = picker.url else { return }
          let version =
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? localized("开发版")
          do {
            try localized("林登思维导图 %@\n问题描述：\n复现步骤：\n预期结果：\n实际结果：\n", version).write(
              to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
          } catch { editor.error = error.localizedDescription }
        }
      }
    }
    Settings { Preferences(delegate: delegate) }
  }
}

struct ExportMenu: View {
  let editor: Editor
  var body: some View {
    Menu {
      Button(localized("PNG 图片…")) { editor.export("png") }
      Button(localized("PDF 文档…")) { editor.export("pdf") }
      Divider()
      Button(localized("Markdown 大纲…")) { editor.export("md") }
      Button(localized("JSON 导图…")) { editor.export("json") }
    } label: {
      Label(localized("导出"), systemImage: "square.and.arrow.up")
    }
  }
}

// Use SwiftUI's property wrapper on CLT installations without the SwiftUI macro plug-in.
typealias ViewState<Value> = SwiftUI.State<Value>
