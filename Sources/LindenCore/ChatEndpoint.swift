import Foundation

/// The base URL, including any proxy path, defines the credential boundary.
public struct ChatEndpoint: Equatable, Sendable {
  public let base: URL
  public let isLocal: Bool
  public var chat: URL { base.appending(path: "chat/completions") }
  public var address: String {
    if base.path.isEmpty && environmentName == nil { return chat.absoluteString }
    return base.absoluteString
  }
  public var models: URL { base.appending(path: "models") }

  public init(_ address: String) throws {
    let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.contains("\\"), !text.contains("%"),
      var parts = URLComponents(string: text, encodingInvalidCharacters: false),
      let host = parts.host?.lowercased(), !host.isEmpty,
      let scheme = parts.scheme?.lowercased(), parts.user == nil, parts.password == nil,
      parts.query == nil, parts.fragment == nil, (1...65535).contains(parts.port ?? 443),
      !parts.path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    else { throw ServiceError.address }
    isLocal = ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host)
    guard scheme == "https" || (scheme == "http" && isLocal) else { throw ServiceError.address }
    parts.scheme = scheme
    parts.host = host
    var path = parts.path
    while path.hasSuffix("/") { path.removeLast() }
    if path.hasSuffix("/chat/completions") {
      path.removeLast("/chat/completions".count)
    } else if path.isEmpty && host != "api.deepseek.com" {
      path = "/v1"
    }
    parts.path = path
    guard let url = parts.url,
      url.host()?.lowercased() == host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    else { throw ServiceError.address }
    base = url
  }

  public var environmentName: String? {
    switch base.absoluteString {
    case "https://api.openai.com/v1": "OPENAI_API_KEY"
    case "https://api.deepseek.com", "https://api.deepseek.com/v1": "DEEPSEEK_API_KEY"
    default: nil
    }
  }

  public var credentialService: String {
    if environmentName == "DEEPSEEK_API_KEY" { return "app.woodti.linden.deepseek" }
    return "app.woodti.linden.chat." + base.absoluteString
  }
}
