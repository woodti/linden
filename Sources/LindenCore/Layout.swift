import Foundation

public struct Placement: Identifiable, Sendable {
  public let topic: Topic
  public let parent: UUID?
  public let depth: Int
  public let side: CGFloat
  public let tint: Int
  public let rect: CGRect
  public var id: UUID { topic.id }
}

public struct Diagram: Sendable {
  public let nodes: [Placement]
  public let frames: [UUID: Placement]
  public let bounds: CGRect

  public init(_ map: MindMap, measure: (Topic, Int) -> CGSize) {
    var sizes = [UUID: CGSize]()
    var heights = [UUID: CGFloat]()
    func groupHeight(_ topics: [Topic], gap: CGFloat) -> CGFloat {
      topics.reduce(0) { $0 + heights[$1.id, default: 0] } + CGFloat(max(0, topics.count - 1)) * gap
    }
    func size(_ topic: Topic, depth: Int) {
      let measured = measure(topic, depth)
      sizes[topic.id] = measured
      let children = topic.folded ? [] : topic.children
      for child in children { size(child, depth: depth + 1) }
      heights[topic.id] = max(measured.height, groupHeight(children, gap: 14))
    }
    let root = map.root
    size(root, depth: 0)
    let center = sizes[root.id]!
    let main = Placement(
      topic: root, parent: nil, depth: 0, side: 0, tint: root.tint ?? 0,
      rect: CGRect(
        x: -center.width / 2, y: -center.height / 2, width: center.width, height: center.height))
    var result = [main]
    func place(_ topics: [(offset: Int, element: Topic)], parent: Placement, side: CGFloat) {
      let gap: CGFloat = parent.depth == 0 ? 56 : 14
      var y = parent.rect.midY - groupHeight(topics.map(\.element), gap: gap) / 2
      for (index, topic) in topics {
        let height = heights[topic.id]!
        let box = sizes[topic.id]!
        let distance: CGFloat = parent.depth == 0 ? 94 : 54
        let x = side > 0 ? parent.rect.maxX + distance : parent.rect.minX - distance - box.width
        let item = Placement(
          topic: topic, parent: parent.id, depth: parent.depth + 1, side: side,
          tint: topic.tint ?? (parent.depth == 0 ? index % 6 : parent.tint),
          rect: CGRect(origin: CGPoint(x: x, y: y + (height - box.height) / 2), size: box))
        result.append(item)
        if !topic.folded { place(Array(topic.children.enumerated()), parent: item, side: side) }
        y += height + gap
      }
    }
    if !root.folded {
      let branches = root.children.enumerated()
      place(branches.filter { map.oneSided || $0.offset.isMultiple(of: 2) }, parent: main, side: 1)
      place(
        branches.filter { !map.oneSided && !$0.offset.isMultiple(of: 2) }, parent: main, side: -1)
    }
    nodes = result
    frames = Dictionary(uniqueKeysWithValues: result.map { ($0.id, $0) })
    bounds = result.reduce(CGRect.null) { $0.union($1.rect) }.insetBy(dx: -20, dy: -14)
  }
}
