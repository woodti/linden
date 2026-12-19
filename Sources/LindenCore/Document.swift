import Foundation

public struct Topic: Codable, Identifiable, Equatable, Sendable {
  public var id = UUID()
  public var title: String
  public var symbol: String?
  public var tint: Int?
  public var folded = false
  public var children: [Topic]

  public init(_ title: String, _ symbol: String? = nil, tint: Int? = nil, children: [Topic] = []) {
    self.title = title
    self.symbol = symbol
    self.tint = tint
    self.children = children
  }

  public var count: Int { 1 + children.reduce(0) { $0 + $1.count } }
  public var height: Int { 1 + (children.map(\.height).max() ?? 0) }
  public var flattened: [Topic] { [self] + children.flatMap(\.flattened) }

  public func path(to key: UUID) -> [Int]? {
    if id == key { return [] }
    for (index, child) in children.enumerated() {
      if let rest = child.path(to: key) { return [index] + rest }
    }
    return nil
  }

  subscript(_ path: ArraySlice<Int>) -> Topic {
    get {
      guard let first = path.first else { return self }
      return children[first][path.dropFirst()]
    }
    // Explicit writeback avoids a recursive coroutine trap in optimized builds.
    set {
      if let first = path.first {
        children[first][path.dropFirst()] = newValue
      } else {
        self = newValue
      }
    }
  }

  public func find(_ key: UUID) -> Topic? { path(to: key).map { self[$0[...]] } }

  public func copyTree() -> Topic {
    var copy = self
    copy.id = UUID()
    copy.children = children.map { $0.copyTree() }
    return copy
  }

  func validate(_ depth: Int, seen: inout Set<UUID>) throws {
    guard depth <= 60, seen.count < 5000, seen.insert(id).inserted,
      !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 256,
      (0..<6).contains(tint ?? 0), (symbol?.count ?? 0) <= 80
    else { throw MapError.invalid }
    for child in children { try child.validate(depth + 1, seen: &seen) }
  }
}

public enum MapError: LocalizedError {
  case invalid, version, move, outline
  public var errorDescription: String? {
    switch self {
    case .invalid: localized("主题无效或超出限制。每张图最多 5000 个主题、60 层，每个主题 1 至 256 字，标识不能重复。")
    case .version: localized("此文件来自更新版本的林登，请先升级应用。")
    case .move: localized("不能将主题移动到自身或它的子分支中。")
    case .outline: localized("大纲为空或缩进不连续。请使用 Markdown 标题、列表或逐行文本。")
    }
  }
}

public enum Patch: Codable, Sendable {
  case rename(UUID, String)
  case insert(UUID, [Topic], after: UUID? = nil)
  case remove(UUID)
  case move(UUID, into: UUID)
  case reorder(UUID, by: Int)
  case fold(UUID)
  case reveal(UUID)
  case style(UUID, symbol: String?, tint: Int?)
  case layout(oneSided: Bool)
}

public struct MindMap: Codable, Identifiable, Equatable, Sendable {
  public private(set) var schemaVersion = 1
  public var metadata: [String: String] = [:]
  public private(set) var root: Topic
  public private(set) var oneSided = false
  public var id: UUID { root.id }
  public init(_ root: Topic) { self.root = root }

  public func validate() throws {
    guard schemaVersion == 1 else { throw MapError.version }
    var seen = Set<UUID>()
    try root.validate(1, seen: &seen)
  }

  public func parent(of key: UUID) -> Topic? {
    guard let path = root.path(to: key), !path.isEmpty else { return nil }
    return root[path.dropLast()]
  }

  @discardableResult public mutating func apply(_ patch: Patch) throws -> UUID {
    var next = self
    let focus = try next.edit(patch)
    try next.validate()
    self = next
    return focus
  }

  private mutating func edit(_ patch: Patch) throws -> UUID {
    func locate(_ key: UUID) throws -> ArraySlice<Int> {
      guard let path = root.path(to: key) else { throw MapError.invalid }
      return path[...]
    }
    switch patch {
    case .rename(let key, let title):
      let path = try locate(key)
      root[path].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
      return key
    case .fold(let key):
      let path = try locate(key)
      if !root[path].children.isEmpty { root[path].folded.toggle() }
      return key
    case .reveal(let key):
      let path = try locate(key)
      for level in 0..<path.count { root[path.prefix(level)].folded = false }
      return key
    case .style(let key, let symbol, let tint):
      let path = try locate(key)
      root[path].symbol = symbol
      root[path].tint = tint
      return key
    case .insert(let key, let items, let after):
      let path = try locate(key)
      let children = root[path].children
      var index = children.count
      if let after {
        guard let previous = children.firstIndex(where: { $0.id == after }) else {
          throw MapError.invalid
        }
        index = previous + 1
      }
      root[path].children.insert(contentsOf: items, at: index)
      root[path].folded = false
      return items.first?.id ?? key
    case .remove(let key):
      let path = try locate(key)
      guard let index = path.last else { throw MapError.move }
      root[path.dropLast()].children.remove(at: index)
      return root[path.dropLast()].id
    case .move(let key, let parent):
      let path = try locate(key)
      guard let index = path.last, root[path].path(to: parent) == nil else { throw MapError.move }
      let item = root[path.dropLast()].children.remove(at: index)
      let dest = try locate(parent)
      root[dest].children.append(item)
      root[dest].folded = false
      return key
    case .reorder(let key, let delta):
      let path = try locate(key)
      guard let index = path.last, delta == 1 || delta == -1,
        root[path.dropLast()].children.indices.contains(index + delta)
      else { return key }
      root[path.dropLast()].children.swapAt(index, index + delta)
      return key
    case .layout(let mode):
      oneSided = mode
      return id
    }
  }

  public static var example: MindMap {
    func branch(_ title: String, _ icon: String, _ titles: [String]) -> Topic {
      Topic(title, icon, children: titles.map { Topic($0) })
    }
    return MindMap(
      Topic(
        localized("京都漫游计划"), "tram.fill",
        children: [
          branch(
            localized("行程安排"), "calendar",
            [localized("周五 · 鸭川散步"), localized("周六 · 岚山小火车"), localized("周日 · 宇治茶屋")]),
          branch(
            localized("交通出行"), "airplane",
            [localized("预订往返机票"), localized("机场快线"), localized("准备交通卡")]),
          branch(
            localized("在地美食"), "fork.knife",
            [localized("锦市场早餐"), localized("町家咖啡馆"), localized("抹茶冰淇淋")]),
          branch(
            localized("住宿选择"), "bed.double.fill",
            [localized("京都站附近"), localized("祇园日式旅馆"), localized("确认入住时间")]),
          branch(
            localized("拍摄清单"), "camera.fill",
            [localized("清晨的竹林"), localized("花见小路"), localized("鸭川落日")]),
          branch(
            localized("随身物品"), "backpack.fill",
            [localized("护照和零钱"), localized("相机与备用电池"), localized("折叠伞")]),
        ]))
  }
}

public struct Library: Codable, Sendable {
  public private(set) var schemaVersion = 1
  public var maps: [MindMap]
  public var active: UUID
  public init(_ map: MindMap) {
    maps = [map]
    active = map.id
  }

  public static func read(_ url: URL) throws -> Library {
    let library = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    guard library.schemaVersion == 1 else { throw MapError.version }
    let ids = Set(library.maps.map(\.id))
    guard ids.count == library.maps.count, ids.contains(library.active) else {
      throw MapError.invalid
    }
    try library.maps.forEach { try $0.validate() }
    return library
  }

  public func save(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(self).write(to: url, options: .atomic)
  }
}

extension MindMap {
  public func duplicate() -> MindMap {
    var copy = self
    copy.root = root.copyTree()
    return copy
  }
}
