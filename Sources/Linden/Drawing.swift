import AppKit
import LindenCore

@MainActor enum Ink {
  static let colors: [NSColor] = [
    .systemBlue, .systemTeal, .systemOrange, .systemPurple, .systemGreen, .systemPink,
  ]

  static func font(_ depth: Int) -> NSFont {
    .systemFont(
      ofSize: depth == 0 ? 21 : depth == 1 ? 16 : 14.5,
      weight: depth == 0 ? .bold : depth == 1 ? .semibold : .regular)
  }

  static func text(_ topic: Topic, _ depth: Int, _ color: NSColor = .labelColor)
    -> NSAttributedString
  {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byCharWrapping
    return NSAttributedString(
      string: topic.title,
      attributes: [.foregroundColor: color, .font: font(depth), .paragraphStyle: style])
  }

  static func iconSpace(_ topic: Topic, _ depth: Int) -> CGFloat {
    topic.symbol == nil ? 0 : depth == 0 ? 32 : 25
  }

  static func measure(_ topic: Topic, _ depth: Int) -> CGSize {
    let width: CGFloat = depth == 0 ? 260 : 204
    let label = text(topic, depth)
    let size = label.boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading]
    ).size
    let padding: CGFloat = depth == 0 ? 44 : depth == 1 ? 32 : 20
    return CGSize(
      width: ceil(size.width) + padding + iconSpace(topic, depth) + 2,
      height: ceil(size.height) + (depth == 0 ? 29 : depth == 1 ? 21 : 13))
  }

  static func draw(
    _ diagram: Diagram, selected: UUID? = nil, hover: UUID? = nil, target: UUID? = nil,
    visible: CGRect = .infinite
  ) {
    for node in diagram.nodes {
      guard let key = node.parent, let parent = diagram.frames[key] else { continue }
      let side = node.side
      let a = parent.rect
      let b = node.rect
      guard a.union(b).intersects(visible) else { continue }
      let start = CGPoint(
        x: side > 0 ? a.maxX - 1 : a.minX + 1, y: parent.depth > 1 ? a.maxY : a.midY)
      let end = CGPoint(x: side > 0 ? b.minX : b.maxX, y: node.depth > 1 ? b.maxY : b.midY)
      let line = NSBezierPath()
      line.move(to: start)
      let swing = (end.x - start.x) * 0.52
      line.curve(
        to: end, controlPoint1: CGPoint(x: start.x + swing, y: start.y),
        controlPoint2: CGPoint(x: end.x - swing, y: end.y))
      if node.depth > 1 { line.line(to: CGPoint(x: side > 0 ? b.maxX : b.minX, y: b.maxY)) }
      line.lineWidth = node.depth == 1 ? 3.5 : 1.65
      line.lineCapStyle = .round
      colors[node.tint].withAlphaComponent(node.depth == 1 ? 0.92 : 0.74).setStroke()
      line.stroke()
    }

    for node in diagram.nodes where node.rect.insetBy(dx: -30, dy: -10).intersects(visible) {
      let d = node.depth
      let r = node.rect
      let ink = d == 0 && node.topic.tint == nil ? NSColor.controlAccentColor : colors[node.tint]
      let radius: CGFloat = d == 0 ? 19 : d == 1 ? 13 : 7
      let box = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
      if d == 0 {
        ink.setFill()
        box.fill()
      } else if d == 1 {
        ink.withAlphaComponent(0.13).setFill()
        box.fill()
      } else if selected == node.id || hover == node.id {
        ink.withAlphaComponent(0.09).setFill()
        box.fill()
      }
      if selected == node.id || target == node.id {
        let outline = NSBezierPath(
          roundedRect: r.insetBy(dx: -4, dy: -4), xRadius: radius + 4, yRadius: radius + 4)
        outline.lineWidth = target == node.id ? 3.5 : 1.8
        ink.withAlphaComponent(0.85).setStroke()
        outline.stroke()
      }
      let space = iconSpace(node.topic, d)
      if let name = node.topic.symbol,
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
      {
        let config = NSImage.SymbolConfiguration(pointSize: d == 0 ? 20 : 15, weight: .semibold)
          .applying(.init(paletteColors: [d == 0 ? .white : ink]))
        if let icon = image.withSymbolConfiguration(config) {
          let edge: CGFloat = d == 0 ? 25 : 19
          let ratio = min(edge / icon.size.width, edge / icon.size.height)
          let size = CGSize(width: icon.size.width * ratio, height: icon.size.height * ratio)
          let x = r.minX + (d == 0 ? 22 : d == 1 ? 16 : 10)
          icon.draw(
            in: CGRect(
              x: x + (edge - size.width) / 2, y: r.midY - size.height / 2, width: size.width,
              height: size.height),
            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
      }
      let label = text(node.topic, d, d == 0 ? .white : .labelColor)
      let width = r.width - space - (d == 0 ? 44 : d == 1 ? 32 : 20)
      let height = ceil(
        label.boundingRect(
          with: CGSize(width: width, height: .greatestFiniteMagnitude),
          options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height)
      label.draw(
        with: CGRect(
          x: r.midX + (space - width) / 2, y: r.midY - height / 2, width: width, height: height + 1),
        options: [.usesLineFragmentOrigin, .usesFontLeading])
      if !node.topic.children.isEmpty && (node.topic.folded || hover == node.id) {
        let circle = node.disclosure
        ink.setFill()
        NSBezierPath(ovalIn: circle).fill()
        let mark = node.topic.folded ? "+" : "−"
        let attributes: [NSAttributedString.Key: Any] = [
          .font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.white,
        ]
        let size = mark.size(withAttributes: attributes)
        mark.draw(
          at: CGPoint(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2),
          withAttributes: attributes)
      }
    }
  }
}

extension Placement {
  var disclosure: CGRect {
    CGRect(
      x: side < 0 ? rect.minX - 21 : rect.maxX + 3, y: (depth > 1 ? rect.maxY : rect.midY) - 9,
      width: 18, height: 18)
  }
}

@MainActor final class ExportView: NSView {
  let diagram: Diagram
  override var isFlipped: Bool { true }
  init(_ diagram: Diagram) {
    self.diagram = diagram
    super.init(frame: CGRect(origin: .zero, size: diagram.bounds.insetBy(dx: -28, dy: -28).size))
    appearance = NSAppearance(named: .aqua)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.white.setFill()
    bounds.fill()
    let transform = NSAffineTransform()
    transform.translateX(by: 28 - diagram.bounds.minX, yBy: 28 - diagram.bounds.minY)
    transform.concat()
    Ink.draw(diagram)
  }
  func data(pdf: Bool) -> Data? {
    if pdf { return dataWithPDF(inside: bounds) }
    guard bounds.width * bounds.height < 12_000_000, max(bounds.width, bounds.height) < 16000,
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(ceil(bounds.width * 2)),
        pixelsHigh: Int(ceil(bounds.height * 2)), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      )
    else { return nil }
    rep.size = bounds.size
    cacheDisplay(in: bounds, to: rep)
    return rep.representation(using: .png, properties: [:])
  }
}
