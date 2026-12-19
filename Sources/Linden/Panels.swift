import LindenCore
import SwiftUI

struct StylePanel: View {
  let editor: Editor
  private let symbols = [
    "star.fill", "heart.fill", "lightbulb.fill", "flag.fill", "calendar", "clock.fill", "book.fill",
    "checkmark.circle.fill", "leaf.fill", "paperplane.fill", "person.fill", "chart.bar.fill",
    "camera.fill", "fork.knife", "house.fill", "bag.fill", "tram.fill", "airplane",
  ]
  var body: some View {
    let topic = editor.current
    VStack(alignment: .leading, spacing: 14) {
      Text(topic.title).font(.headline).lineLimit(1)
      HStack(spacing: 9) {
        ForEach(-1..<6, id: \.self) { index in
          Button {
            editor.apply(.style(topic.id, symbol: topic.symbol, tint: index < 0 ? nil : index))
          } label: {
            Circle().fill(index < 0 ? Color.secondary : Color(nsColor: Ink.colors[index]))
              .frame(width: 23, height: 23)
              .overlay {
                if (topic.tint ?? -1) == index {
                  Image(systemName: "checkmark").foregroundStyle(.white).bold()
                } else if index == -1 {
                  Image(systemName: "arrow.counterclockwise").foregroundStyle(.white)
                }
              }
          }.help(index < 0 ? "自动配色" : ["蓝色", "青色", "橙色", "紫色", "绿色", "粉色"][index])
        }
      }.buttonStyle(.plain)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
        ForEach(symbols, id: \.self) { name in
          Button {
            editor.apply(.style(topic.id, symbol: name, tint: topic.tint))
          } label: {
            Image(systemName: name).frame(width: 26, height: 24)
              .foregroundStyle(name == topic.symbol ? Color.accentColor : Color.primary)
          }.buttonStyle(.plain)
        }
      }
      Button("移除图标") { editor.apply(.style(topic.id, symbol: nil, tint: topic.tint)) }.disabled(
        topic.symbol == nil)
      Divider()
      Picker(
        "布局",
        selection: Binding(
          get: { editor.map.oneSided }, set: { editor.apply(.layout(oneSided: $0), fit: true) })
      ) {
        Text("双向").tag(false)
        Text("向右").tag(true)
      }.pickerStyle(.segmented)
    }.padding(20).frame(width: 270)
  }
}

struct IdeasPanel: View {
  let editor: Editor
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openSettings) private var openSettings
  @ViewState private var draft = ""
  @ViewState private var running = false
  @ViewState private var notice = ""
  @ViewState private var task: Task<Void, Never>?
  @AppStorage("provider") private var provider = Provider.apple
  @AppStorage("chatBase") private var address = ServiceSettings.openAI
  @AppStorage("chatModel") private var model = ""
  @ViewState private var writing = WritingTarget()
  @ViewState private var pending: Request?
  private let local = LocalIdeas()

  private struct Request: Identifiable {
    let id = UUID()
    let endpoint: ChatEndpoint
    let model: String
    let topic: Topic
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("拓展「\(editor.current.title)」", systemImage: "sparkles").font(.title2.bold()).lineLimit(
        1)
      Picker("智能服务", selection: $provider) {
        Text("Apple 智能").tag(Provider.apple)
        Text("OpenAI 兼容接口").tag(Provider.compatible)
      }.pickerStyle(.segmented).disabled(running)
      if provider == .compatible {
        HStack {
          Button("生成建议") {
            do {
              let endpoint = try ChatEndpoint(address)
              guard !model.isEmpty else { throw ServiceError.model }
              pending = Request(endpoint: endpoint, model: model, topic: editor.current)
            } catch { notice = error.localizedDescription }
          }.disabled(running || model.isEmpty)
          if running { ProgressView().controlSize(.small) }
          Text(model.isEmpty ? "请先设置服务地址和模型" : model).lineLimit(1).truncationMode(.middle)
          Spacer()
          Button("配置…") {
            editor.ideaDraft = (editor.selected, draft)
            dismiss()
            Task { @MainActor in
              try? await Task.sleep(for: .milliseconds(250))
              openSettings()
            }
          }.disabled(running)
        }
        Text(address).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(
          .middle)
      } else if let reason = local.unavailableReason {
        Text(reason).font(.callout).foregroundStyle(.secondary)
      } else {
        HStack {
          Button("用 Apple 端侧模型生成") { generate(nil) }.disabled(running)
          if running { ProgressView().controlSize(.small) }
        }
      }
      HStack {
        Text("每行一个子主题，缩进表示下一级。").font(.callout)
        Spacer()
        Button("写作工具", systemImage: "pencil.and.scribble") { writing.show() }
          .disabled(running || !NSWritingToolsCoordinator.isWritingToolsAvailable)
          .help("使用系统写作工具创作或改写大纲")
      }
      DraftEditor(text: $draft, target: writing, editable: !running)
        .frame(height: 154).clipShape(.rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
      if !notice.isEmpty { Text(notice).foregroundStyle(.secondary).font(.callout).lineLimit(2) }
      HStack {
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("添加分支") {
          do {
            let items = try Topic.parseOutline(draft)
            var check = editor.map
            let change = Patch.insert(editor.selected, items)
            try check.apply(change)
            dismiss()
            editor.apply(change, fit: true)
          } catch { notice = error.localizedDescription }
        }.keyboardShortcut(.defaultAction).disabled(
          running || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }.padding(22).frame(width: 500)
      .onAppear {
        if let saved = editor.ideaDraft, saved.id == editor.selected { draft = saved.text }
        editor.ideaDraft = nil
      }
      .onDisappear { task?.cancel() }
      .onChange(of: provider) { notice = "" }
      .alert(item: $pending) { request in
        Alert(
          title: Text("发送这个标题？"),
          message: Text(
            "「\(request.topic.title)」\n\n\(request.endpoint.chat.absoluteString)\n\(request.model)\n\n仅发送所选标题和固定指令。请确认地址可信，调用可能产生费用。"
          ),
          primaryButton: .default(Text("发送并生成")) { generate(request) },
          secondaryButton: .cancel(Text("取消")))
      }
  }

  private func generate(_ request: Request?) {
    notice = ""
    running = true
    let topic = request?.topic ?? editor.current
    task = Task {
      defer { running = false }
      do {
        let client: any IdeaProvider
        if let request {
          client = try ChatCompletions(
            endpoint: request.endpoint, key: Secrets(endpoint: request.endpoint).key(),
            model: request.model)
        } else {
          client = local
        }
        let titles = try await client.suggest(
          topic: topic.title, context: editor.map.root.title, existing: topic.children.map(\.title))
        try Task.checkCancellation()
        if titles.isEmpty {
          notice = "未生成新建议，可以手动填写。"
        } else {
          draft += (draft.isEmpty ? "" : "\n") + titles.joined(separator: "\n")
        }
      } catch let error as ServiceError { notice = error.localizedDescription } catch {
        notice = "暂时无法生成建议，请稍后重试或手动填写。"
      }
    }
  }
}

struct FindPanel: View {
  let editor: Editor
  @Environment(\.dismiss) private var dismiss
  @ViewState private var query = ""
  @ViewState private var selected = 0
  @FocusState private var focus: Bool
  private struct Entry: Identifiable {
    let id: String
    let title: String
    let icon: String
    let action: () -> Void
  }
  private var matches: [Entry] {
    let commands = [
      Entry(id: "new", title: "新建导图", icon: "square.and.pencil") { editor.newMap() },
      Entry(id: "add", title: "添加子主题", icon: "plus") { editor.add() },
      Entry(id: "suggest", title: "智能拓展", icon: "sparkles") { editor.show(.ideas) },
      Entry(id: "fit", title: "适合窗口", icon: "arrow.up.left.and.arrow.down.right") {
        editor.board?.fit()
      },
      Entry(id: "import", title: "导入大纲或导图", icon: "square.and.arrow.down") { editor.importMap() },
    ]
    let nodes = editor.map.root.flattened.map { topic in
      Entry(id: topic.id.uuidString, title: topic.title, icon: topic.symbol ?? "circle") {
        editor.apply(.reveal(topic.id))
      }
    }
    return (commands + nodes).filter {
      query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
    }
  }
  private func run(_ entry: Entry) {
    dismiss()
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(220))
      entry.action()
    }
  }
  var body: some View {
    let results = matches
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "magnifyingglass")
        TextField("查找主题或命令", text: $query).textFieldStyle(.plain).font(.title3).focused($focus)
          .onSubmit { if results.indices.contains(selected) { run(results[selected]) } }
          .onKeyPress(.downArrow) {
            selected = min(max(0, results.count - 1), selected + 1)
            return .handled
          }
          .onKeyPress(.upArrow) {
            selected = max(0, selected - 1)
            return .handled
          }
      }.padding(16)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 2) {
            if results.isEmpty { Text("没有找到匹配的主题或命令").foregroundStyle(.secondary).padding() }
            ForEach(Array(results.enumerated()), id: \.element.id) { i, item in
              Button {
                run(item)
              } label: {
                Label(item.title, systemImage: item.icon).lineLimit(1).padding(9)
                  .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                  .background(
                    i == selected ? Color.accentColor.opacity(0.16) : .clear,
                    in: .rect(cornerRadius: 8))
              }.buttonStyle(.plain).id(i)
            }
          }.padding(8)
        }.onChange(of: selected) { proxy.scrollTo(selected) }
      }
    }.frame(width: 450, height: 370).onAppear { focus = true }.onChange(of: query) { selected = 0 }
  }
}
