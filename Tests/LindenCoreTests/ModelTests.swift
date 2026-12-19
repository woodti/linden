import Foundation
import Testing

@testable import LindenCore

@Test func outline() throws {
  let map = MindMap.example
  let result = try Topic.parseOutline(map.root.markdown())
  #expect(result.count == 1)
  #expect(result.first?.markdown() == map.root.markdown())
}

@Test func transactionalEdits() throws {
  var map = MindMap.example
  let original = map
  let a = map.root.children[0]
  let b = map.root.children[1]
  #expect(throws: MapError.self) { try map.apply(.move(a.id, into: a.children[0].id)) }
  #expect(throws: MapError.self) { try map.apply(.insert(map.id, [a])) }
  #expect(throws: MapError.self) { try map.apply(.remove(map.id)) }
  #expect(throws: MapError.self) { try map.apply(.rename(a.id, "  ")) }
  #expect(original == map)
  try map.apply(.fold(b.id))
  try map.apply(.move(a.id, into: b.id))
  #expect(map.parent(of: a.id)?.id == b.id)
  #expect(map.root.find(b.id)?.folded == false)
  try map.apply(.reorder(a.id, by: -1))
  #expect(map.root.find(b.id)?.children[2].id == a.id)
  try map.apply(.remove(a.id))
  #expect(map.root.find(a.children[0].id) == nil)
}

@Test func layouts() throws {
  var map = MindMap.example
  let child = map.root.children[0]
  try map.apply(.insert(child.id, [Topic("多层", children: [Topic("更深一层")])]))
  for single in [false, true] {
    try map.apply(.layout(oneSided: single))
    let graph = Diagram(map) { item, _ in
      CGSize(width: item.title.count * 28, height: item.title.count * 10)
    }
    for (i, node) in graph.nodes.enumerated() {
      #expect(graph.bounds.contains(node.rect))
      if single { #expect(node.side >= 0) }
      for next in graph.nodes.dropFirst(i + 1) { #expect(!node.rect.intersects(next.rect)) }
    }
  }
  try map.apply(.fold(child.id))
  let folded = Diagram(map) { _, _ in CGSize(width: 100, height: 36) }
  #expect(folded.frames[child.children[0].id] == nil)
  try map.apply(.reveal(child.children[0].id))
  #expect(map.root.find(child.id)?.folded == false)
}

@Test func diskRoundTrip() throws {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: url) }
  var map = MindMap.example
  map.metadata["test"] = "示例"
  try Library(map).save(url)
  #expect(try Library.read(url).maps == [map])
  var json = try #require(
    try JSONSerialization.jsonObject(with: JSONEncoder().encode(map)) as? [String: Any])
  json["schemaVersion"] = 2
  let future = try JSONDecoder().decode(
    MindMap.self, from: JSONSerialization.data(withJSONObject: json))
  #expect(throws: MapError.self) { try future.validate() }
}

@Test func bulkInsert() throws {
  let items = try Topic.parseOutline("周末\n  - 阅读\n    - 科幻\n出游")
  #expect(items.count == 2)
  #expect(items.first?.height == 3)
  var map = MindMap(Topic("周计划"))
  try map.apply(.insert(map.id, items))
  try map.apply(.insert(map.id, [items[0].copyTree()], after: items[0].id))
  #expect(map.root.count == 8)
  #expect(throws: MapError.self) { try Topic.parseOutline("  ") }
}
