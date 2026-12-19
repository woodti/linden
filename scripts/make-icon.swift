import AppKit

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
  UUID().uuidString + ".iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }
func draw(_ pixels: Int) -> Data {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  let c = NSGraphicsContext.current!.cgContext
  let scale = CGFloat(pixels) / 512
  c.scaleBy(x: scale, y: scale)
  let bg = NSBezierPath(
    roundedRect: NSRect(x: 50, y: 50, width: 412, height: 412), xRadius: 96, yRadius: 96)
  NSColor.systemBlue.setFill()
  c.saveGState()
  c.setShadow(
    offset: CGSize(width: 0, height: -5), blur: 10,
    color: NSColor.black.withAlphaComponent(0.18).cgColor)
  bg.fill()
  c.restoreGState()
  NSColor.white.set()
  let stem = NSBezierPath()
  stem.lineWidth = 27
  stem.lineCapStyle = .round
  stem.move(to: CGPoint(x: 147, y: 256))
  stem.line(to: CGPoint(x: 351, y: 256))
  for y in [CGFloat(146), 366] {
    stem.move(to: CGPoint(x: 181, y: 256))
    stem.curve(
      to: CGPoint(x: 318, y: y), controlPoint1: CGPoint(x: 262, y: 256),
      controlPoint2: CGPoint(x: 221, y: y))
  }
  stem.stroke()
  for (x, y, r) in [(150, 256, 53), (322, 146, 39), (362, 256, 39), (322, 366, 39)] {
    NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill()
  }
  return bitmap.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
  for multiplier in [1, 2] {
    let png = draw(size * multiplier)
    let suffix = multiplier == 1 ? "" : "@2x"
    try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    if size == 512 && multiplier == 1 { try png.write(to: URL(fileURLWithPath: "docs/icon.png")) }
    if size == 32 && multiplier == 1 { try png.write(to: URL(fileURLWithPath: "dist/icon-32.png")) }
  }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", folder.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
