import LindenCore
import SwiftUI

struct Workspace: View {
  @Bindable var editor: Editor
  @ViewState private var visibility: NavigationSplitViewVisibility = .all
  @ViewState private var restoreSidebar = false
  @ViewState private var panelHeight: CGFloat = 320
  @ViewState private var dragStart: CGFloat?
  var body: some View {
    NavigationSplitView(columnVisibility: $visibility) {
      Sidebar(editor: editor)
        .navigationSplitViewColumnWidth(min: 174, ideal: 218, max: 320)
        .toolbar {
          ToolbarItem {
            Button(localized("新建导图"), systemImage: "square.and.pencil") { editor.newMap() }.help(
              localized("新建导图  ⌘N"))
          }
        }
    } detail: {
      GeometryReader { area in
        VStack(spacing: 0) {
          MapCanvas(editor: editor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomLeading) { ZoomBar(editor: editor).padding(20) }
            .overlay(alignment: .bottomTrailing) {
              ViewThatFits {
                Text(localized("⇥ 子主题     ↩ 同级主题     空格 折叠     ⌘K 查找")).fixedSize()
                Text(localized("⇥ 子主题     ↩ 同级主题")).fixedSize()
                EmptyView()
              }.foregroundStyle(.secondary).font(.callout).padding(.leading, 235).padding(
                .trailing, 24
              )
              .padding(.bottom, 32)
            }
          if editor.console.visible {
            let limit = max(150, area.size.height - 180)
            let height = min(panelHeight, limit)
            Divider().frame(height: 7).contentShape(Rectangle())
              .accessibilityLabel(localized("调整终端高度"))
              .onHover { inside in
                if inside { NSCursor.resizeUpDown.set() } else { NSCursor.arrow.set() }
              }
              .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                  .onChanged { value in
                    if dragStart == nil { dragStart = height }
                    panelHeight = min(
                      limit, max(150, (dragStart ?? height) - value.translation.height))
                  }.onEnded { _ in dragStart = nil })
            AgentPanel(console: editor.console).frame(height: height)
          }
        }
      }
      .onChange(of: editor.console.visible) {
        if !editor.console.visible { editor.board?.focusSelection() }
      }
      .navigationTitle(editor.map.root.title)
      .navigationSubtitle(
        editor.map.root.count == 1
          ? localized("1 个主题") : localized("%d 个主题", editor.map.root.count)
      )
      .toolbar { tools }
    }
    .onGeometryChange(for: Bool.self) {
      $0.size.width < 900
    } action: { small in
      if small && visibility != .detailOnly {
        restoreSidebar = true
        visibility = .detailOnly
      } else if !small && restoreSidebar {
        visibility = .all
        restoreSidebar = false
      }
    }
    .sheet(item: $editor.panel, onDismiss: { editor.board?.focusSelection() }) { mode in
      switch mode {
      case .ideas: IdeasPanel(editor: editor)
      case .search: FindPanel(editor: editor)
      }
    }
    .alert(
      localized("林登思维导图"),
      isPresented: Binding(get: { editor.error != nil }, set: { if !$0 { editor.error = nil } })
    ) {
      Button(localized("好")) { editor.error = nil }
    } message: {
      Text(editor.error ?? "")
    }
    .confirmationDialog(
      localized("删除这张导图？"),
      isPresented: Binding(
        get: { editor.pendingDeletion != nil }, set: { if !$0 { editor.pendingDeletion = nil } }),
      titleVisibility: .visible, presenting: editor.pendingDeletion
    ) { item in
      Button(localized("删除「%@」", item.root.title), role: .destructive) { editor.delete(item.id) }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
      if let window = note.object as? NSWindow, window == editor.board?.window {
        editor.board?.finishEditing()
        editor.save()
      }
    }
  }

  @ToolbarContentBuilder private var tools: some ToolbarContent {
    ToolbarItemGroup {
      Button(localized("撤销"), systemImage: "arrow.uturn.backward") { editor.undo() }.disabled(
        !editor.canUndo
      )
      .help(localized("撤销  ⌘Z"))
      Button(localized("重做"), systemImage: "arrow.uturn.forward") { editor.undo(redo: true) }
        .disabled(
          !editor.canRedo
        ).help(localized("重做  ⇧⌘Z"))
    }
    ToolbarSpacer(.fixed)
    ToolbarItemGroup {
      Button(localized("子主题"), systemImage: "plus") { editor.add() }.help(localized("添加子主题  Tab"))
      Button(localized("同级主题"), systemImage: "arrow.turn.down.right") { editor.add(sibling: true) }
        .help(
          localized("添加同级主题  Return"))
      Button(localized("样式与布局"), systemImage: "paintbrush") { editor.showStyle.toggle() }
        .popover(isPresented: $editor.showStyle) { StylePanel(editor: editor) }
        .help(localized("主题样式与布局"))
    }
    ToolbarSpacer(.fixed)
    ToolbarItem {
      Button(localized("智能拓展"), systemImage: "sparkles") { editor.show(.ideas) }.help(
        localized("智能拓展或粘贴大纲  ⇧⌘I"))
    }
    ToolbarItem {
      Button(localized("查找"), systemImage: "magnifyingglass") { editor.show(.search) }.help(
        localized("查找主题与命令  ⌘K"))
    }
    ToolbarItem {
      Button(localized("AI 终端"), systemImage: editor.console.visible ? "terminal.fill" : "terminal")
      {
        editor.toggleConsole()
      }.help(localized("AI 终端  ⇧⌘T"))
    }
    ToolbarItem { ExportMenu(editor: editor).help(localized("导出导图或大纲")) }
  }
}

struct ZoomBar: View {
  let editor: Editor
  var body: some View {
    HStack(spacing: 6) {
      Button(localized("缩小"), systemImage: "minus") { editor.board?.zoom(1 / 1.2) }.help(
        localized("缩小  ⌘−"))
      Text("\(editor.zoom)%").monospacedDigit().frame(width: 49)
      Button(localized("放大"), systemImage: "plus") { editor.board?.zoom(1.2) }.help(
        localized("放大  ⌘+"))
      Divider().frame(height: 16).padding(.horizontal, 4)
      Button(localized("适合窗口"), systemImage: "arrow.up.left.and.arrow.down.right") {
        editor.board?.fit()
      }
      .help(localized("适合窗口  ⌘0"))
    }.buttonStyle(.borderless).labelStyle(.iconOnly).foregroundStyle(.primary)
      .padding(.horizontal, 15).frame(height: 38).glassEffect(.regular, in: .capsule)
  }
}

struct Sidebar: View {
  let editor: Editor
  var body: some View {
    List {
      Section(localized("我的导图")) {
        ForEach(editor.library.maps) { item in
          Button {
            editor.open(item.id)
          } label: {
            Label(item.root.title, systemImage: "point.3.connected.trianglepath.dotted")
              .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(
                Rectangle())
          }
          .buttonStyle(.plain)
          .listRowBackground(item.id == editor.map.id ? Color.primary.opacity(0.09) : Color.clear)
          .contextMenu {
            Button(localized("重命名")) {
              editor.open(item.id)
              editor.board?.beginEditing()
            }
            Button(localized("创建副本")) { editor.newMap(item.duplicate()) }
            Divider()
            Button(localized("删除…"), role: .destructive) { editor.pendingDeletion = item }
          }
        }
      }
      Section(localized("分支大纲")) {
        ForEach(Array(editor.map.root.children.enumerated()), id: \.element.id) { i, topic in
          Button {
            editor.apply(.reveal(topic.id))
          } label: {
            HStack(spacing: 10) {
              Image(systemName: topic.symbol ?? "circle.fill").frame(width: 17)
                .foregroundStyle(Color(nsColor: Ink.colors[topic.tint ?? i % 6]))
              Text(topic.title).lineLimit(1)
              Spacer()
              if !topic.children.isEmpty {
                Text("\(topic.count-1)").font(.caption).foregroundStyle(.secondary)
              }
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
            .listRowBackground(
              editor.selected == topic.id ? Color.primary.opacity(0.08) : Color.clear)
        }
      }
    }
    .listStyle(.sidebar)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Button(localized("导入"), systemImage: "square.and.arrow.down") { editor.importMap() }.help(
          localized("导入 Markdown、文本或 JSON  ⌘O"))
        Spacer()
        Text(editor.dirty ? localized("未保存") : localized("本机存储")).font(.caption).foregroundStyle(
          .secondary)
      }.buttonStyle(.borderless).padding(16)
    }
  }
}
