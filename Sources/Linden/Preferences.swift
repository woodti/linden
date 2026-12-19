import LindenCore
import Security
import SwiftUI

#if canImport(Sparkle)
  import Sparkle
#endif

struct Secrets {
  let endpoint: ChatEndpoint
  private var item: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: endpoint.credentialService, kSecAttrAccount as String: "api-key",
    ]
  }
  func stored() throws -> String? {
    var query = item
    query[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data,
      let key = String(data: data, encoding: .utf8)
    else { throw ServiceError.keychain }
    return key
  }
  func environment() -> String? {
    guard let name = endpoint.environmentName else { return nil }
    let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".env")
    var paths = [home]
    #if DEBUG
      paths.append(URL(fileURLWithPath: ".env"))
    #endif
    for path in paths {
      if let text = try? String(contentsOf: path, encoding: .utf8),
        let value = ChatCompletions.dotenvValue(text, named: name)
      {
        return value
      }
    }
    return nil
  }
  func key() throws -> String {
    guard let value = try stored() ?? environment() else {
      if endpoint.isLocal { return "" }
      throw ServiceError.missingKey
    }
    return value
  }
  func save(_ value: String) throws {
    let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty, clean.utf8.allSatisfy({ (33...126).contains($0) }) else {
      throw ServiceError.missingKey
    }
    let data = [kSecValueData as String: Data(clean.utf8)]
    let status = SecItemUpdate(item as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound {
      var insert = item
      insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      insert[kSecValueData as String] = Data(clean.utf8)
      guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else {
        throw ServiceError.keychain
      }
    } else if status != errSecSuccess {
      throw ServiceError.keychain
    }
  }
  func remove() throws {
    let status = SecItemDelete(item as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw ServiceError.keychain
    }
  }
}

enum Provider: String { case apple, compatible }

enum ServiceSettings {
  static let openAI = "https://api.openai.com/v1"
  static let deepSeek = "https://api.deepseek.com"

  static func migrate(_ defaults: UserDefaults) {
    guard defaults.string(forKey: "chatBase") == nil else { return }
    let old = defaults.string(forKey: "provider")
    if old == "deepseek" || defaults.string(forKey: "deepseekModel") != nil {
      defaults.set(
        defaults.string(forKey: "deepseekModel") ?? "deepseek-flash", forKey: "chatModel")
      defaults.set(deepSeek, forKey: "chatBase")
      if old == "deepseek" { defaults.set(Provider.compatible.rawValue, forKey: "provider") }
    }
  }
}

struct Preferences: View {
  let delegate: AppDelegate
  @AppStorage("provider") private var provider = Provider.apple
  @AppStorage("chatBase") private var savedAddress = ServiceSettings.openAI
  @AppStorage("chatModel") private var savedModel = ""
  @ViewState private var address = ""
  @ViewState private var model = ""
  @ViewState private var draft = ""
  @ViewState private var message = ""
  @ViewState private var source = ""
  @ViewState private var hasSaved = false
  @ViewState private var testing = false
  @ViewState private var choices = [String]()
  @ViewState private var checks = false
  @ViewState private var downloads = false
  @ViewState private var removeKey = false

  var body: some View {
    Form {
      Section(localized("智能拓展")) {
        Picker(localized("默认服务"), selection: $provider) {
          Text(localized("Apple 智能")).tag(Provider.apple)
          Text(localized("OpenAI 兼容接口")).tag(Provider.compatible)
        }
        Label(
          NSWritingToolsCoordinator.isWritingToolsAvailable
            ? localized("系统写作工具可用") : localized("系统写作工具暂不可用"),
          systemImage: "pencil.and.scribble")
        Text(LocalIdeas().unavailableReason ?? localized("Apple 端侧模型可用。")).font(.callout)
          .foregroundStyle(
            .secondary)
      }
      Section(localized("OpenAI 兼容接口")) {
        HStack {
          TextField(
            localized("服务地址"), text: Binding(get: { address }, set: { changeAddress($0) }),
            prompt: Text("https://api.openai.com/v1")
          )
          .autocorrectionDisabled()
          Menu(localized("预设")) {
            Button("OpenAI") { changeAddress(ServiceSettings.openAI) }
            Button("DeepSeek") {
              changeAddress(ServiceSettings.deepSeek)
              model = "deepseek-flash"
            }
            Button(localized("本机 Ollama")) { changeAddress("http://localhost:11434/v1") }
            Button(localized("自定义")) { changeAddress("") }
          }.fixedSize()
        }
        SecureField(
          "API Key",
          text: Binding(
            get: { draft },
            set: {
              draft = $0
              message = ""
              choices = []
            }), prompt: Text(hasSaved ? localized("已保存，留空保持不变") : localized("输入密钥或访问令牌"))
        ).autocorrectionDisabled()
        if !source.isEmpty { Text(source).font(.caption).foregroundStyle(.secondary) }
        HStack {
          TextField(localized("模型 ID"), text: $model, prompt: Text(localized("填写模型名称或从列表选择")))
            .autocorrectionDisabled()
          if !choices.isEmpty {
            Menu(localized("选择模型")) {
              ForEach(choices, id: \.self) { id in Button(id) { model = id } }
            }.fixedSize()
          }
        }
        HStack {
          Button(localized("测试并获取模型")) { test() }
          if testing { ProgressView().controlSize(.small) }
          if hasSaved { Button(localized("移除密钥"), role: .destructive) { removeKey = true } }
          Spacer()
          Button(localized("保存配置")) { save() }.buttonStyle(.borderedProminent)
        }
        if !message.isEmpty {
          Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        Text(localized("可填写基础地址或完整的 /chat/completions 地址。测试只读取模型列表。密钥按地址保存在本机钥匙串。")).font(.caption)
          .foregroundStyle(.secondary)
      }.disabled(testing)
        .confirmationDialog(
          localized("移除此地址的钥匙串密钥？"), isPresented: $removeKey, titleVisibility: .visible
        ) {
          Button(localized("移除"), role: .destructive) {
            do {
              try Secrets(endpoint: ChatEndpoint(address)).remove()
              draft = ""
              refresh()
              message = localized("已移除。")
            } catch { message = error.localizedDescription }
          }
        }
      Section(localized("软件更新")) {
        Toggle(localized("自动检查更新"), isOn: $checks).onChange(of: checks) {
          delegate.updater.updater.automaticallyChecksForUpdates = checks
        }
        Toggle(localized("自动下载并安装更新"), isOn: $downloads).disabled(!checks).onChange(of: downloads) {
          delegate.updater.updater.automaticallyDownloadsUpdates = downloads
        }
      }
    }.formStyle(.grouped).frame(width: 560, height: 635)
      .onAppear {
        address = savedAddress
        model = savedModel
        refresh()
        checks = delegate.updater.updater.automaticallyChecksForUpdates
        downloads = delegate.updater.updater.automaticallyDownloadsUpdates
      }.onDisappear { draft = "" }
  }

  private func changeAddress(_ value: String) {
    guard value != address else { return }
    draft = ""
    address = value
    model = value == savedAddress ? savedModel : ""
    choices = []
    message = ""
    refresh()
  }
  private func refresh() {
    hasSaved = false
    source = ""
    guard let endpoint = try? ChatEndpoint(address) else { return }
    let secrets = Secrets(endpoint: endpoint)
    do {
      hasSaved = try secrets.stored() != nil
      if hasSaved {
        source = localized("此地址已配置钥匙串密钥")
      } else if let name = endpoint.environmentName, secrets.environment() != nil {
        source = localized("已从 ~/.env 读取 ") + name
      } else if endpoint.isLocal {
        source = localized("若本机服务不要求认证，可留空。")
      }
    } catch { source = error.localizedDescription }
  }

  private func save() {
    do {
      let endpoint = try ChatEndpoint(address)
      let id = model.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !id.isEmpty, !id.contains(where: \.isNewline) else { throw ServiceError.model }
      let secrets = Secrets(endpoint: endpoint)
      if !draft.isEmpty { try secrets.save(draft) } else { _ = try secrets.key() }
      savedAddress = endpoint.address
      savedModel = id
      address = savedAddress
      model = id
      draft = ""
      provider = .compatible
      refresh()
      message = localized("已保存，智能拓展将使用此接口。")
    } catch { message = error.localizedDescription }
  }

  private func test() {
    testing = true
    message = localized("正在读取模型列表…")
    choices = []
    Task {
      defer { testing = false }
      do {
        let endpoint = try ChatEndpoint(address)
        let key = draft.isEmpty ? try Secrets(endpoint: endpoint).key() : draft
        let client = ChatCompletions(endpoint: endpoint, key: key, model: model)
        choices = try await client.listModels()
        if model.isEmpty && choices.count == 1 { model = choices[0] }
        message =
          choices.count == 1
          ? localized("已连接，找到 1 个模型。") : localized("已连接，找到 %d 个模型。", choices.count)
      } catch { message = error.localizedDescription }
    }
  }
}
