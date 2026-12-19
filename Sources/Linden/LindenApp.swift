import LindenCore
import SwiftUI

#if canImport(Sparkle)
  import Sparkle
#endif

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  weak var editor: Editor?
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
    alert.messageText = "有修改未能保存"
    alert.informativeText = "返回应用导出 JSON 备份，或放弃未保存的修改。"
    alert.addButton(withTitle: "返回")
    alert.addButton(withTitle: "放弃修改并退出")
    return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
  }
}

@main struct LindenApp: App {
  init() { ServiceSettings.migrate(.standard) }
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @ViewState private var editor = Editor()
  var body: some Scene {
    Window("林登思维导图", id: "map") {
      Workspace(editor: editor)
        .frame(minWidth: 670, minHeight: 470)
        .onAppear { delegate.editor = editor }
    }
    .defaultSize(width: 1220, height: 790)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("新建导图") { editor.newMap() }.keyboardShortcut("n")
        Button("导入大纲或导图…") { editor.importMap() }.keyboardShortcut("o")
        Button("保存") {
          editor.board?.finishEditing()
          editor.save()
        }.keyboardShortcut("s")
        ExportMenu(editor: editor)
      }
      CommandGroup(replacing: .undoRedo) {
        Button("撤销") { editor.undo() }.keyboardShortcut("z")
        Button("重做") { editor.undo(redo: true) }.keyboardShortcut(
          "z", modifiers: [.command, .shift])
      }
      CommandGroup(after: .appInfo) {
        #if canImport(Sparkle)
          Button("检查更新…") { delegate.updater.checkForUpdates(nil) }
        #else
          Button("查看更新方式…") {
            editor.error = "当前为本地版本，尚未连接更新源。新版可通过安装包覆盖安装，导图库会保留。"
          }
        #endif
      }
      CommandMenu("主题") {
        Button("编辑主题") { editor.board?.beginEditing() }.keyboardShortcut(.return)
        Button("新增子主题") { editor.add() }.keyboardShortcut("j")
        Button("新增同级主题") { editor.add(sibling: true) }.keyboardShortcut(
          "j", modifiers: [.shift, .command])
        Button("折叠或展开") { editor.apply(.fold(editor.selected)) }.keyboardShortcut("b")
        Button("上移分支") { editor.apply(.reorder(editor.selected, by: -1)) }.keyboardShortcut(
          .upArrow, modifiers: [.option, .command])
        Button("下移分支") { editor.apply(.reorder(editor.selected, by: 1)) }.keyboardShortcut(
          .downArrow, modifiers: [.option, .command])
        Divider()
        Button("查找主题与命令…") { editor.show(.search) }.keyboardShortcut("k")
        Button("查找主题…") { editor.show(.search) }.keyboardShortcut("f")
        Button("写作工具…") {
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
        Button("智能拓展…") { editor.show(.ideas) }.keyboardShortcut(
          "i", modifiers: [.shift, .command])
        Divider()
        Button("放大") { editor.board?.zoom(1.2) }.keyboardShortcut("=")
        Button("缩小") { editor.board?.zoom(1 / 1.2) }.keyboardShortcut("-")
        Button("适合窗口") { editor.board?.fit() }.keyboardShortcut("0")
      }
      SidebarCommands()
      CommandGroup(replacing: .help) {
        Button("反馈问题…") {
          let picker = NSSavePanel()
          picker.nameFieldStringValue = "林登使用反馈.txt"
          guard picker.runModal() == .OK, let url = picker.url else { return }
          let version =
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "开发版"
          do {
            try "林登思维导图 \(version)\n问题描述：\n复现步骤：\n预期结果：\n实际结果：\n".write(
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
      Button("PNG 图片…") { editor.export("png") }
      Button("PDF 文档…") { editor.export("pdf") }
      Divider()
      Button("Markdown 大纲…") { editor.export("md") }
      Button("JSON 导图…") { editor.export("json") }
    } label: {
      Label("导出", systemImage: "square.and.arrow.up")
    }
  }
}

// Use SwiftUI's property wrapper on CLT installations without the SwiftUI macro plug-in.
typealias ViewState<Value> = SwiftUI.State<Value>
