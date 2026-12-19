import Foundation

public enum MapFile {
  public static let maxBytes = 8_388_608

  public static func read(_ url: URL) throws -> MindMap {
    let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard url.isFileURL, info.isRegularFile == true, let size = info.fileSize, size <= maxBytes
    else { throw MapError.invalid }
    let data = try Data(contentsOf: url)
    let ext = url.pathExtension.lowercased()
    return try decode(
      data,
      outlineTitle: ["json", "linden"].contains(ext)
        ? nil : url.deletingPathExtension().lastPathComponent)
  }

  public static func decode(_ data: Data, outlineTitle: String? = nil) throws -> MindMap {
    guard data.count <= maxBytes else { throw MapError.invalid }
    let result: MindMap
    if let outlineTitle {
      guard let text = String(data: data, encoding: .utf8) else { throw MapError.outline }
      let topics = try Topic.parseOutline(text)
      result = MindMap(topics.count == 1 ? topics[0] : Topic(outlineTitle, children: topics))
    } else {
      result = try JSONDecoder().decode(MindMap.self, from: data)
    }
    try result.validate()
    return result
  }
}

/// Compact public command format. UUIDs are stable across edits. Local aliases
/// let a single batch add descendants to a topic that does not yet have an ID.
public struct MapCommand: Codable, Sendable {
  public var op: String
  public var id: String?
  public var parent: String?
  public var title: String?
  public var alias: String?
  public var by: Int?
  public var oneSided: Bool?

  public init(add title: String, to parent: UUID) {
    self.op = "add"
    self.title = title
    self.parent = parent.uuidString
  }

  public struct Invalid: LocalizedError {
    public let index: Int
    public var errorDescription: String? { "Invalid operation at index \(index)" }
  }

  public static func applying(_ data: Data, to original: MindMap, selected: UUID? = nil) throws
    -> MindMap
  {
    guard data.count <= MapFile.maxBytes,
      let objects = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
      (1...500).contains(objects.count)
    else { throw MapError.invalid }
    let commands = try JSONDecoder().decode([MapCommand].self, from: data)
    var result = original
    var ids = ["root": original.id]
    if let selected { ids["selected"] = selected }
    for (index, command) in commands.enumerated() {
      let invalid = Invalid(index: index)
      func fields(_ names: Set<String>) throws {
        guard Set(objects[index].keys).isSubset(of: names.union(["op"])) else { throw invalid }
      }
      func resolve(_ reference: String?) throws -> UUID {
        guard let reference, let id = ids[reference] ?? UUID(uuidString: reference) else {
          throw invalid
        }
        return id
      }
      let patch: Patch
      switch command.op {
      case "add":
        try fields(["parent", "title", "alias"])
        guard let title = command.title else { throw invalid }
        let topic = Topic(title)
        if let key = command.alias {
          guard !key.isEmpty, key.count <= 80, ids[key] == nil, UUID(uuidString: key) == nil
          else { throw invalid }
          ids[key] = topic.id
        }
        patch = .insert(try resolve(command.parent), [topic])
      case "rename":
        try fields(["id", "title"])
        guard let title = command.title else { throw invalid }
        patch = .rename(try resolve(command.id), title)
      case "move":
        try fields(["id", "parent"])
        patch = .move(try resolve(command.id), into: try resolve(command.parent))
      case "remove", "fold", "reveal":
        try fields(["id"])
        let id = try resolve(command.id)
        patch =
          command.op == "remove" ? .remove(id) : command.op == "fold" ? .fold(id) : .reveal(id)
      case "reorder":
        try fields(["id", "by"])
        guard let by = command.by, [-1, 1].contains(by) else { throw invalid }
        patch = .reorder(try resolve(command.id), by: by)
      case "layout":
        try fields(["oneSided"])
        guard let mode = command.oneSided else { throw invalid }
        patch = .layout(oneSided: mode)
      default: throw invalid
      }
      do { try result.apply(patch) } catch { throw invalid }
    }
    return result
  }
}
