import Foundation
import Testing

@Test func translationsMatch() throws {
  let resources = URL(filePath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Resources")
  func table(_ language: String) throws -> [String: String] {
    let file = resources.appending(path: "\(language).lproj/Localizable.strings")
    return try #require(
      PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        as? [String: String])
  }
  let chinese = try table("zh-Hans")
  let english = try table("en")
  #expect(chinese.keys == english.keys)
  #expect(english["检查更新…"] == "Check for Updates…")
  for (key, value) in english {
    #expect(!value.isEmpty)
    #expect(key.matches(of: /%[@d]/).map { String($0.output) }
      == value.matches(of: /%[@d]/).map { String($0.output) })
  }
}
