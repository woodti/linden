import Foundation
import Testing

@testable import LindenCore

@Test func agentLaunchPathAndEnvironment() throws {
  let home = URL(filePath: "/private/tmp").appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: home) }
  let bin = home.appending(path: ".local/bin")
  try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
  let cursor = bin.appending(path: "cursor-agent")
  try FileManager.default.createSymbolicLink(
    at: cursor, withDestinationURL: URL(filePath: "/usr/bin/true"))
  let paths = AgentTool.searchPaths(home: home, path: ".:/bin:/usr/bin:/bin:relative")
  #expect(paths.first == bin.path)
  #expect(paths.allSatisfy { $0.hasPrefix("/") })
  #expect(Set(paths).count == paths.count)
  #expect(AgentTool.cursor.executable(in: paths)?.path == cursor.path)
  #expect(!AgentTool.canLaunch(bin))
  let helpers = home.appending(path: "Linden.app/Contents/Helpers")
  let env = AgentTool.environment(
    home: home, helper: helpers,
    inherited: ["LINDEN_API_KEY": "fixture", "TOKEN": "fixture", "PATH": "/bin:/usr/bin"])
  #expect(env["LINDEN_API_KEY"] == nil && env["TOKEN"] == nil)
  #expect(env["TERM"] == "xterm-256color")
  #expect(env["PATH"]?.hasPrefix(helpers.path + ":") == true)
}
