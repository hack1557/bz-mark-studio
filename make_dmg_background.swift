import AppKit

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/dmg-background.png"
let version = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "2.0.4"
let W: CGFloat = 760
let H: CGFloat = 330
let scale: CGFloat = 2

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(W * scale),
    pixelsHigh: Int(H * scale),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("无法创建位图\n", stderr)
    exit(1)
}
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: alpha)
}

func topRect(_ x: CGFloat, _ topY: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
    NSRect(x: x, y: H - topY - h, width: w, height: h)
}

func fillRoundRect(_ rect: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, lineWidth: CGFloat = 1) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill()
    path.fill()
    if let stroke {
        stroke.setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }
}

func drawText(_ text: String, centerX: CGFloat, topY: CGFloat, width: CGFloat, font: NSFont, color: NSColor) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byTruncatingTail
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    let height = font.ascender - font.descender + font.leading + 4
    let rect = NSRect(x: centerX - width / 2, y: H - topY - height, width: width, height: height)
    (text as NSString).draw(in: rect, withAttributes: attrs)
}

let bg = NSGradient(starting: color(0xFBFBFD), ending: color(0xE9E9EF))!
bg.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)

drawText("水印合成工具 \(version)", centerX: W / 2, topY: 28, width: 620,
         font: NSFont.systemFont(ofSize: 27, weight: .semibold), color: color(0x1D1D1F))
drawText("拖入 Applications 安装；首次打开若被拦截，请右键 App → 打开", centerX: W / 2, topY: 66, width: 680,
         font: NSFont.systemFont(ofSize: 13, weight: .regular), color: color(0x6E6E73))

let cardY: CGFloat = 102
let cardW: CGFloat = 158
let cardH: CGFloat = 150
let leftX: CGFloat = 126
let rightX: CGFloat = W - 126 - cardW

for x in [leftX, rightX] {
    let rect = topRect(x, cardY, cardW, cardH)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.10)
    shadow.shadowBlurRadius = 18
    shadow.shadowOffset = NSSize(width: 0, height: -5)
    shadow.set()
    fillRoundRect(rect, radius: 24, fill: NSColor.white.withAlphaComponent(0.82),
                  stroke: color(0xD8D8DF, alpha: 0.9), lineWidth: 1)
    NSShadow().set()
}

let arrowY = H - cardY - cardH / 2
let arrowColor = color(0xA1A1AA)
let line = NSBezierPath()
line.lineWidth = 3
line.lineCapStyle = .round
line.move(to: NSPoint(x: 326, y: arrowY))
line.line(to: NSPoint(x: 424, y: arrowY))
arrowColor.setStroke()
line.stroke()

let head = NSBezierPath()
head.lineWidth = 3
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.move(to: NSPoint(x: 410, y: arrowY + 11))
head.line(to: NSPoint(x: 424, y: arrowY))
head.line(to: NSPoint(x: 410, y: arrowY - 11))
arrowColor.setStroke()
head.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else {
    fputs("无法编码 PNG\n", stderr)
    exit(1)
}
try data.write(to: URL(fileURLWithPath: outputPath))
print(outputPath)
