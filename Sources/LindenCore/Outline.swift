import Foundation

extension Topic {
  public func markdown(level: Int = 0) -> String {
    let prefix = level == 0 ? "# " : String(repeating: "  ", count: level - 1) + "- "
    return prefix + title.replacingOccurrences(of: "\n", with: " ") + "\n"
      + children.map { $0.markdown(level: level + 1) }.joined()
  }

  public static func parseOutline(_ text: String) throws -> [Topic] {
    var stack: [(indent: Int, topic: Topic)] = []
    var roots: [Topic] = []
    func finish() {
      let item = stack.removeLast()
      if stack.isEmpty {
        roots.append(item.topic)
      } else {
        stack[stack.count - 1].topic.children.append(item.topic)
      }
    }
    var heading = 0
    var count = 0
    for raw in text.split(whereSeparator: \.isNewline) {
      let line = raw.replacingOccurrences(of: "\t", with: "    ")
      var label = line.trimmingCharacters(in: .whitespaces)
      guard !label.isEmpty else { continue }
      let hashes = label.prefix { $0 == "#" }.count
      let indent: Int
      if (1...6).contains(hashes), label.dropFirst(hashes).first == " " {
        heading = hashes
        indent = hashes * 10000
        label = String(label.dropFirst(hashes + 1))
      } else {
        indent = heading * 10000 + 1 + line.prefix { $0 == " " }.count
        if ["- ", "* ", "+ ", "• "].contains(String(label.prefix(2))) { label.removeFirst(2) }
      }
      while let last = stack.last, last.indent >= indent { finish() }
      count += 1
      guard stack.count < 60, count <= 5000, label.count <= 256, !label.isEmpty else {
        throw MapError.invalid
      }
      stack.append((indent, Topic(label)))
    }
    while !stack.isEmpty { finish() }
    guard !roots.isEmpty else { throw MapError.outline }
    return roots
  }
}
