import Foundation

public enum AgentTool: String, CaseIterable, Sendable {
  case codex = "Codex"
  case cursor = "Cursor"
  case agy = "agy"

  public var command: String {
    switch self {
    case .codex: "codex"
    case .cursor: "cursor-agent"
    case .agy: "agy"
    }
  }

  public static func searchPaths(home: URL, path: String) -> [String] {
    let candidates =
      [
        home.appending(path: ".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin",
        home.appending(path: ".npm-global/bin").path, home.appending(path: ".bun/bin").path,
      ] + path.split(separator: ":").map(String.init) + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    var seen = Set<String>()
    return candidates.filter { $0.hasPrefix("/") && seen.insert($0).inserted }
  }

  public func executable(in directories: [String]) -> URL? {
    for path in directories where path.hasPrefix("/") {
      let url = URL(filePath: path).appending(path: command)
      if Self.canLaunch(url) { return url }
    }
    return nil
  }

  public static func canLaunch(_ url: URL) -> Bool {
    guard url.isFileURL, FileManager.default.isExecutableFile(atPath: url.path) else {
      return false
    }
    return (try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]))?
      .isRegularFile == true
  }

  public static func environment(home: URL, helper: URL, inherited: [String: String]) -> [String:
    String]
  {
    var env = inherited.filter {
      [
        "USER", "LOGNAME", "LANG", "LC_CTYPE", "TMPDIR", "SHELL",
        "SSH_AUTH_SOCK", "XDG_CONFIG_HOME", "CFFIXED_USER_HOME",
      ].contains($0.key)
    }
    env["HOME"] = home.path
    env["TERM"] = "xterm-256color"
    env["COLORTERM"] = "truecolor"
    env["TERM_PROGRAM"] = "Linden"
    env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
    env["PATH"] = ([helper.path] + searchPaths(home: home, path: inherited["PATH"] ?? "")).joined(
      separator: ":")
    return env
  }
}
