import AppKit
import CoreImage
import ImageIO
import MapKit
import UniformTypeIdentifiers

// MARK: - 数据模型

enum PhotoOrientation {
    case portrait
    case landscape

    var label: String {
        switch self {
        case .portrait: return "竖版"
        case .landscape: return "横版"
        }
    }
}

struct GPSLocation: Equatable {
    var latitude: Double
    var longitude: Double
    var name: String?

    var coordinateText: String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }

    var displayText: String {
        if let name, !name.isEmpty {
            return "\(name)（\(coordinateText)）"
        }
        return coordinateText
    }

    var coordinateWatermarkText: String {
        let latHemisphere = latitude >= 0 ? "N" : "S"
        let lonHemisphere = longitude >= 0 ? "E" : "W"
        return String(format: "%.6f° %@   ·   %.6f° %@",
                      abs(latitude), latHemisphere,
                      abs(longitude), lonHemisphere)
    }

}

struct CoordinateBadgeContent {
    let coordinate: String
}

enum CoordinateBadgeRenderer {
    struct Badge {
        let image: CGImage
        let rect: CGRect
    }

    static func make(content: CoordinateBadgeContent,
                     canvasWidth: CGFloat,
                     canvasHeight: CGFloat) -> Badge? {
        guard canvasWidth > 1, canvasHeight > 1 else { return nil }

        let minDimension = min(canvasWidth, canvasHeight)
        var fontSize = max(42, min(225, minDimension * 0.02625))
        let gold = NSColor(calibratedRed: 1.0, green: 0.83, blue: 0.48, alpha: 1)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail

        func measuredFontSize() -> NSFont {
            NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
        }

        func textSize(using font: NSFont) -> CGSize {
            content.coordinate.boundingRect(
                with: CGSize(width: canvasWidth * 0.92, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [
                    .font: font,
                    .kern: fontSize * 0.018,
                    .paragraphStyle: paragraph
                ],
                context: nil
            ).size
        }

        var coordinateFont = measuredFontSize()
        var coordinateSize = textSize(using: coordinateFont)
        var iconSize = fontSize * 1.02
        let iconSpacing = fontSize * 0.42
        var groupWidth = iconSize + iconSpacing + coordinateSize.width

        // 超宽全景图等情况下按画布宽度自适应，避免坐标贴边或被截断。
        let maxGroupWidth = canvasWidth * 0.88
        if groupWidth > maxGroupWidth {
            fontSize *= maxGroupWidth / groupWidth
            coordinateFont = measuredFontSize()
            coordinateSize = textSize(using: coordinateFont)
            iconSize = fontSize * 1.02
            groupWidth = iconSize + iconSpacing + coordinateSize.width
        }

        let textWidth = ceil(coordinateSize.width)
        let textHeight = ceil(coordinateSize.height)
        let groupHeight = max(iconSize, textHeight)
        let scrimHeight = ceil(fontSize * 6.1)
        let bottomInset = fontSize * 1.72

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: Int(canvasWidth),
            height: Int(scrimHeight),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let graphicsContext = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext

        let gradientColors = [
            NSColor.black.withAlphaComponent(0).cgColor,
            NSColor.black.withAlphaComponent(0.30).cgColor,
            NSColor.black.withAlphaComponent(0.58).cgColor
        ] as CFArray
        if let scrimGradient = CGGradient(colorsSpace: colorSpace,
                                          colors: gradientColors,
                                          locations: [0, 0.55, 1]) {
            context.drawLinearGradient(
                scrimGradient,
                start: CGPoint(x: 0, y: scrimHeight),
                end: CGPoint(x: 0, y: 0),
                options: []
            )
        }

        let groupX = (canvasWidth - groupWidth) / 2
        let iconY = bottomInset + (groupHeight - iconSize) / 2
        let textY = bottomInset + (groupHeight - textHeight) / 2

        if let pinBase = NSImage(systemSymbolName: "location.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: fontSize * 0.90, weight: .semibold)) {
            let iconRect = CGRect(x: groupX, y: iconY, width: iconSize, height: iconSize)
            let tintedPin = NSImage(size: iconRect.size, flipped: false) { rect in
                pinBase.draw(in: rect)
                gold.setFill()
                rect.fill(using: .sourceIn)
                return true
            }
            NSGraphicsContext.saveGraphicsState()
            let iconShadow = NSShadow()
            iconShadow.shadowColor = NSColor(white: 0, alpha: 0.42)
            iconShadow.shadowBlurRadius = fontSize * 0.16
            iconShadow.shadowOffset = CGSize(width: 0, height: -fontSize * 0.035)
            iconShadow.set()
            tintedPin.draw(in: iconRect)
            NSGraphicsContext.restoreGraphicsState()
        }

        let textRect = CGRect(x: groupX + iconSize + iconSpacing,
                              y: textY,
                              width: textWidth + fontSize * 0.08,
                              height: textHeight)
        NSGraphicsContext.saveGraphicsState()
        let textShadow = NSShadow()
        textShadow.shadowColor = NSColor(white: 0, alpha: 0.55)
        textShadow.shadowBlurRadius = fontSize * 0.12
        textShadow.shadowOffset = CGSize(width: 0, height: -fontSize * 0.045)
        textShadow.set()
        content.coordinate.draw(in: textRect, withAttributes: [
            .font: coordinateFont,
            .foregroundColor: NSColor.white,
            .kern: fontSize * 0.018,
            .paragraphStyle: paragraph
        ])
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.restoreGraphicsState()

        guard let image = context.makeImage() else { return nil }

        return Badge(
            image: image,
            rect: CGRect(x: 0,
                         y: canvasHeight - scrimHeight,
                         width: canvasWidth,
                         height: scrimHeight)
        )
    }
}

let hnyWatermarkID = "builtin-hny"
let horizontalAlphaWatermarkID = "builtin-horizontal-alpha"
let verticalAlphaWatermarkID = "builtin-vertical-alpha"

enum WatermarkLayoutMetrics {
    /// 有效水印宽度占输出画布宽度的默认比例。0.30 以原羊年标识竖图视觉大小为基准。
    static let defaultPortraitVisibleWidthRatio: CGFloat = 0.30
    static let defaultLandscapeVisibleWidthRatio: CGFloat = 0.30
    static let edgeMarginRatio: CGFloat = 0.035
}

struct WatermarkAsset: Equatable {
    let id: String
    var name: String
    let builtInFileName: String?
    let isBuiltIn: Bool
}

private struct CustomWatermarkRecord: Codable {
    let id: String
    var name: String
    let fileName: String
}

final class WatermarkStore {
    static let shared = WatermarkStore()

    let directory: URL
    private let metadataURL: URL
    private(set) var customAssets: [WatermarkAsset] = []
    private let imageCache = NSCache<NSString, NSImage>()
    private let contentImageCache = NSCache<NSString, NSImage>()
    private let selectedKey = "watermarkTool.selectedWatermarkID"
    private let hiddenBuiltInKey = "watermarkTool.hiddenBuiltInWatermarkIDs"
    private let exclusivePassword = "1234"
    private(set) var exclusiveWatermarkUnlocked = false
    private var hiddenBuiltInIDs: Set<String> = []

    private let bundledAssets: [WatermarkAsset] = [
        WatermarkAsset(id: hnyWatermarkID,
                       name: "原创羊年水印",
                       builtInFileName: hnyWatermarkFileName,
                       isBuiltIn: true),
        WatermarkAsset(id: horizontalAlphaWatermarkID,
                       name: "横版2027水印",
                       builtInFileName: "横图2027水印（透明底）.png",
                       isBuiltIn: true),
        WatermarkAsset(id: verticalAlphaWatermarkID,
                       name: "竖版2027水印",
                       builtInFileName: "竖图2027水印（透明底）.png",
                       isBuiltIn: true)
    ]

    var builtInAssets: [WatermarkAsset] {
        bundledAssets.filter { !hiddenBuiltInIDs.contains($0.id) }
    }

    var allAssets: [WatermarkAsset] { builtInAssets + customAssets }

    private var firstSelectableID: String? {
        allAssets.first { isUsable(id: $0.id) }?.id
    }

    var selectedID: String {
        get {
            if let stored = UserDefaults.standard.string(forKey: selectedKey),
               !stored.isEmpty,
               asset(id: stored) != nil,
               isUsable(id: stored) {
                return stored
            }

            let fallback = firstSelectableID ?? ""
            if fallback.isEmpty {
                UserDefaults.standard.removeObject(forKey: selectedKey)
            } else {
                UserDefaults.standard.set(fallback, forKey: selectedKey)
            }
            return fallback
        }
        set {
            guard !newValue.isEmpty else {
                UserDefaults.standard.removeObject(forKey: selectedKey)
                return
            }
            guard asset(id: newValue) != nil, isUsable(id: newValue) else { return }
            UserDefaults.standard.set(newValue, forKey: selectedKey)
        }
    }

    func isUsable(id: String) -> Bool {
        id != hnyWatermarkID || exclusiveWatermarkUnlocked
    }

    @discardableResult
    func unlockExclusiveWatermark(password: String) -> Bool {
        guard password == exclusivePassword else { return false }
        exclusiveWatermarkUnlocked = true
        return true
    }

    private init() {
        if let override = ProcessInfo.processInfo.environment["WATERMARK_TOOL_SUPPORT_DIR"], !override.isEmpty {
            directory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            let base = support ?? URL(fileURLWithPath: NSTemporaryDirectory())
            directory = base.appendingPathComponent("WatermarkTool/Watermarks", isDirectory: true)
        }
        metadataURL = directory.appendingPathComponent("watermarks.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        imageCache.countLimit = 40
        contentImageCache.countLimit = 40
        hiddenBuiltInIDs = Set(UserDefaults.standard.stringArray(forKey: hiddenBuiltInKey) ?? [])
        loadMetadata()
    }

    func canRemove(id: String) -> Bool {
        guard let target = bundledAssets.first(where: { $0.id == id }) else {
            return customAssets.contains { $0.id == id }
        }
        return target.id == horizontalAlphaWatermarkID || target.id == verticalAlphaWatermarkID
    }

    func asset(id: String) -> WatermarkAsset? {
        allAssets.first { $0.id == id }
    }

    func image(for id: String) -> NSImage? {
        let key = id as NSString
        if let cached = imageCache.object(forKey: key) { return cached }

        guard let asset = asset(id: id) else { return nil }
        let url: URL?
        if let fileName = asset.builtInFileName {
            url = Bundle.main.url(forResource: fileName, withExtension: nil)
                ?? Bundle.main.resourceURL?.appendingPathComponent(fileName)
        } else {
            url = directory.appendingPathComponent("\(id).png")
        }

        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }

    /// 返回裁掉透明边缘后的水印。布局、预览和导出都以“有效像素”为准，
    /// 避免素材四周预留的透明空白导致默认宽度看起来过小。
    func contentImage(for id: String) -> NSImage? {
        let key = ("content-" + id) as NSString
        if let cached = contentImageCache.object(forKey: key) { return cached }
        guard let full = image(for: id) else { return nil }
        guard let tiffData = full.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let cgImage = bitmapRep.cgImage else {
            return full
        }

        let crop = alphaContentCrop(in: bitmapRep)
        let croppedCG = cgImage.cropping(to: crop) ?? cgImage
        let result = NSImage(cgImage: croppedCG,
                             size: NSSize(width: croppedCG.width, height: croppedCG.height))
        contentImageCache.setObject(result, forKey: key)
        return result
    }

    private func alphaContentCrop(in bitmapRep: NSBitmapImageRep) -> CGRect {
        let width = bitmapRep.pixelsWide
        let height = bitmapRep.pixelsHigh
        let fullRect = CGRect(x: 0, y: 0, width: width, height: height)

        // 不透明 JPG 等素材没有 Alpha 通道，直接使用整图。
        guard bitmapRep.samplesPerPixel >= 4,
              let pixels = bitmapRep.bitmapData else {
            return fullRect
        }

        let bytesPerRow = bitmapRep.bytesPerRow
        let samplesPerPixel = bitmapRep.samplesPerPixel
        let alphaIndex = bitmapRep.bitmapFormat.contains(.alphaFirst) ? 0 : samplesPerPixel - 1
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        // NSBitmapImageRep 的像素行按左上到右下排列；这里的 y 可直接用于 CGImage 裁剪矩形。
        for y in 0..<height {
            let row = pixels.advanced(by: y * bytesPerRow)
            for x in 0..<width where row[x * samplesPerPixel + alphaIndex] > 8 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }

        guard maxX >= minX, maxY >= minY else { return fullRect }

        let padding = 2
        let x = max(0, minX - padding)
        let y = max(0, minY - padding)
        let right = min(width, maxX + padding + 1)
        let bottom = min(height, maxY + padding + 1)
        return CGRect(x: x, y: y, width: right - x, height: bottom - y)
    }

    @discardableResult
    func addImage(from sourceURL: URL, displayName: String? = nil) throws -> WatermarkAsset {
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        guard let sourceImage = NSImage(contentsOf: sourceURL),
              let tiff = sourceImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "WatermarkStore", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "无法读取该图片，请使用 PNG、JPG 或 TIFF 格式。"])
        }

        let id = UUID().uuidString
        let fileName = "\(id).png"
        let fileURL = directory.appendingPathComponent(fileName)
        try pngData.write(to: fileURL, options: .atomic)

        let fallbackName = displayName
            ?? sourceURL.deletingPathExtension().lastPathComponent
        let name = Self.sanitizedName(fallbackName)
        customAssets.append(WatermarkAsset(id: id, name: name, builtInFileName: nil, isBuiltIn: false))
        if selectedID.isEmpty {
            selectedID = id
        }
        do {
            try persist()
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            customAssets.removeAll { $0.id == id }
            throw error
        }
        return customAssets.last!
    }

    func rename(id: String, name: String) {
        guard let index = customAssets.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = Self.sanitizedName(name)
        customAssets[index].name = cleaned
        try? persist()
    }

    func remove(id: String) {
        guard canRemove(id: id) else { return }
        let wasSelected = selectedID == id

        imageCache.removeObject(forKey: id as NSString)
        contentImageCache.removeObject(forKey: ("content-" + id) as NSString)

        if let index = customAssets.firstIndex(where: { $0.id == id }) {
            customAssets.remove(at: index)
            try? FileManager.default.removeItem(at: directory.appendingPathComponent("\(id).png"))
            try? persist()
        } else {
            hiddenBuiltInIDs.insert(id)
            UserDefaults.standard.set(Array(hiddenBuiltInIDs), forKey: hiddenBuiltInKey)
        }

        if wasSelected {
            selectedID = firstSelectableID ?? ""
        }
    }

    static func sanitizedName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let collapsed = trimmed.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return String(collapsed.prefix(60)).isEmpty ? "未命名水印" : String(collapsed.prefix(60))
    }

    private func loadMetadata() {
        guard let data = try? Data(contentsOf: metadataURL),
              let records = try? JSONDecoder().decode([CustomWatermarkRecord].self, from: data) else {
            return
        }
        let fm = FileManager.default
        customAssets = records.compactMap { record in
            let fileURL = directory.appendingPathComponent(record.fileName)
            guard fm.fileExists(atPath: fileURL.path) else { return nil }
            return WatermarkAsset(id: record.id,
                                  name: record.name,
                                  builtInFileName: nil,
                                  isBuiltIn: false)
        }
    }

    private func persist() throws {
        let records = customAssets.map {
            CustomWatermarkRecord(id: $0.id, name: $0.name, fileName: "\($0.id).png")
        }
        let data = try JSONEncoder().encode(records)
        try data.write(to: metadataURL, options: .atomic)
    }
}

enum ThemeMode: String {
    case system
    case dark
    case light

    var segmentIndex: Int {
        switch self {
        case .system: return 0
        case .dark: return 1
        case .light: return 2
        }
    }

    init(segmentIndex: Int) {
        switch segmentIndex {
        case 1: self = .dark
        case 2: self = .light
        default: self = .system
        }
    }
}

let hnyWatermarkFileName = "羊年HNY标识-B缩小30%-微调透明底.png"
let appVersion = "2.0.4"
let appDisplayName = "水印合成工具"

struct AppTheme {
    let window: NSColor
    let sidebar: NSColor
    let panel: NSColor
    let preview: NSColor
    let text: NSColor
    let secondaryText: NSColor
    let accent: NSColor

    static let dark = AppTheme(
        window: NSColor(red: 0.067, green: 0.075, blue: 0.094, alpha: 1),
        sidebar: NSColor(red: 0.086, green: 0.098, blue: 0.125, alpha: 1),
        panel: NSColor(red: 0.106, green: 0.122, blue: 0.153, alpha: 1),
        preview: NSColor(red: 0.055, green: 0.063, blue: 0.082, alpha: 1),
        text: NSColor(white: 0.72, alpha: 1),
        secondaryText: NSColor(white: 0.56, alpha: 1),
        accent: NSColor(calibratedRed: 0.91, green: 0.77, blue: 0.47, alpha: 1)
    )

    static let light = AppTheme(
        window: NSColor(red: 0.93, green: 0.945, blue: 0.97, alpha: 1),
        sidebar: NSColor(red: 0.965, green: 0.972, blue: 0.985, alpha: 1),
        panel: NSColor(red: 0.965, green: 0.972, blue: 0.985, alpha: 1),
        preview: NSColor(red: 0.84, green: 0.865, blue: 0.90, alpha: 1),
        text: NSColor(red: 0.16, green: 0.19, blue: 0.24, alpha: 1),
        secondaryText: NSColor(red: 0.38, green: 0.42, blue: 0.49, alpha: 1),
        accent: NSColor(calibratedRed: 0.58, green: 0.42, blue: 0.12, alpha: 1)
    )
}

struct PhotoDimensions {
    let width: Int
    let height: Int
    let orientation: PhotoOrientation
}

enum PhotoEditGeometry {
    static func transformedSize(source: CGSize, rotationQuarters: Int) -> CGSize {
        let q = ((rotationQuarters % 4) + 4) % 4
        return q == 1 || q == 3 ? CGSize(width: source.height, height: source.width) : source
    }

    static func orientation(for size: CGSize) -> PhotoOrientation {
        size.height > size.width ? .portrait : .landscape
    }

    /// 左上角坐标系中，将旧尺寸内的矩形随画面顺时针旋转 90°。
    static func rotateRectClockwise(_ rect: CGRect, in oldSize: CGSize) -> CGRect {
        CGRect(x: oldSize.height - rect.maxY,
               y: rect.minX,
               width: rect.height,
               height: rect.width)
    }

    static func mirrorRectHorizontally(_ rect: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: size.width - rect.maxX,
               y: rect.minY,
               width: rect.width,
               height: rect.height)
    }

    /// 在原生 y-up 的 CGContext 坐标系中绘制照片变换。
    /// 调用前应按输出尺寸完成 clip；crop 使用左上角原点坐标。
    static func drawTransformedSource(_ image: CGImage,
                                       sourceSize: CGSize,
                                       crop: CGRect?,
                                       rotationQuarters: Int,
                                       mirrored: Bool,
                                       in context: CGContext) {
        let q = ((rotationQuarters % 4) + 4) % 4
        let fullSize = transformedSize(source: sourceSize, rotationQuarters: q)

        if let crop {
            let cropYUp = fullSize.height - crop.minY - crop.height
            context.translateBy(x: -crop.minX, y: -cropYUp)
        }

        context.translateBy(x: fullSize.width / 2, y: fullSize.height / 2)
        if mirrored {
            context.scaleBy(x: -1, y: 1)
        }
        context.rotate(by: -CGFloat.pi / 2 * CGFloat(q))
        context.draw(image,
                     in: CGRect(x: -sourceSize.width / 2,
                                y: -sourceSize.height / 2,
                                width: sourceSize.width,
                                height: sourceSize.height))
    }
}

struct WatermarkLayout: Equatable {
    var scale: CGFloat
    var rect: CGRect
}

final class PhotoItem {
    let id = UUID()
    let url: URL
    let dimensions: PhotoDimensions
    let thumbnail: NSImage?
    var scale: CGFloat
    var rect: CGRect
    var watermarkID: String
    var rotationQuarters: Int = 0
    var mirrored: Bool = false
    /// 位于旋转/镜像之后、裁切之前的完整画面坐标中。
    var cropRect: CGRect?
    /// 关闭图片编辑时，水印使用原始照片坐标系；开启编辑时使用编辑后坐标系。
    /// 两套布局分别保留，避免旋转/裁切后在原图与成品图之间做近似线性映射。
    var sourceWatermarkLayout: WatermarkLayout
    var editedWatermarkLayout: WatermarkLayout?

    init(url: URL,
         dimensions: PhotoDimensions,
         thumbnail: NSImage?,
         scale: CGFloat,
         rect: CGRect,
         watermarkID: String = verticalAlphaWatermarkID) {
        self.url = url
        self.dimensions = dimensions
        self.thumbnail = thumbnail
        self.scale = scale
        self.rect = rect
        self.watermarkID = watermarkID
        self.sourceWatermarkLayout = WatermarkLayout(scale: scale, rect: rect)
    }

    var sourceSize: CGSize {
        CGSize(width: dimensions.width, height: dimensions.height)
    }

    var transformedSize: CGSize {
        PhotoEditGeometry.transformedSize(source: sourceSize, rotationQuarters: rotationQuarters)
    }

    var outputSize: CGSize {
        cropRect?.size ?? transformedSize
    }

    var outputOrientation: PhotoOrientation {
        PhotoEditGeometry.orientation(for: outputSize)
    }

    lazy var fileSizeText: String = {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            return "文件大小未知"
        }
        return String(format: "%.2f MB", Double(size) / 1_000_000)
    }()

    var displayName: String { url.lastPathComponent }
}

// MARK: - 预览视图

final class PreviewView: NSView {
    var photo: CGImage?
    var imageSize = CGSize.zero
    var watermark: NSImage?
    var watermarkRect: CGRect?
    var coordinateBadgeImage: CGImage?
    var coordinateBadgeRect: CGRect?
    var sourceImageSize = CGSize.zero
    var rotationQuarters = 0
    var imageMirrored = false
    var appliedCropRect: CGRect?
    var appliesEdits = true
    var isCropping = false
    var cropAspect: CGFloat?
    private var cropDraftRect: CGRect?
    private var cropDragMode: CropDragMode?
    private var cropDragStartPoint: CGPoint?
    private var cropDragStartRect: CGRect?
    var onCropChanged: ((CGRect) -> Void)?
    var isDarkTheme = true
    var theme: AppTheme = .dark {
        didSet {
            layer?.backgroundColor = theme.preview.cgColor
            needsDisplay = true
        }
    }
    var onOpenURLs: (([URL]) -> Void)?

    private enum CropDragMode {
        case move, nw, n, ne, e, se, s, sw, w
    }

    /// 仅用于预览查看的整体缩放/平移，不影响导出坐标。
    private var viewZoom: CGFloat = 1
    private var panOffset = CGSize.zero

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = AppTheme.dark.preview.cgColor
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        theme.preview.setFill()
        bounds.fill()

        guard imageSize.width > 0, imageSize.height > 0 else {
            drawEmptyHint()
            return
        }

        let fit = imageFitRect()
        NSColor(calibratedWhite: isDarkTheme ? 1 : 0, alpha: isDarkTheme ? 0.045 : 0.08).setFill()
        fit.fill()

        if let photo {
            drawPhoto(photo, in: fit)
        }

        if !isCropping,
           let watermark,
           let displayRect = displayWatermarkRect(),
           let watermarkCG = watermark.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            drawCGImage(watermarkCG, in: displayRect)
        }

        if !isCropping,
           let badgeImage = coordinateBadgeImage,
           let badgeRect = displayCoordinateBadgeRect() {
            drawCGImage(badgeImage, in: badgeRect)
        }

        if isCropping {
            drawCropOverlay(in: fit)
        }
    }

    /// 在 isFlipped = true 的视图中按“左上角原点”绘制 CGImage。
    private func drawCGImage(_ image: CGImage, in rect: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        context.restoreGState()
    }

    private func drawPhoto(_ image: CGImage, in fit: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext,
              imageSize.width > 0, imageSize.height > 0 else { return }

        context.saveGState()
        context.translateBy(x: fit.minX, y: fit.maxY)
        context.scaleBy(x: fit.width / imageSize.width, y: -fit.height / imageSize.height)
        context.clip(to: CGRect(origin: .zero, size: imageSize))

        if appliesEdits {
            PhotoEditGeometry.drawTransformedSource(
                image,
                sourceSize: sourceImageSize == .zero ? imageSize : sourceImageSize,
                crop: isCropping ? nil : appliedCropRect,
                rotationQuarters: rotationQuarters,
                mirrored: imageMirrored,
                in: context
            )
        } else {
            context.draw(image, in: CGRect(origin: .zero, size: imageSize))
        }
        context.restoreGState()
    }

    private func drawEmptyHint() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: theme.secondaryText,
            .paragraphStyle: paragraph
        ]
        let text = "把一张或多张 JPG 拖到这里\n或点击右侧“添加 JPG 照片”"
        let size = text.size(withAttributes: attrs)
        let rect = CGRect(x: (bounds.width - size.width) / 2,
                          y: (bounds.height - size.height) / 2,
                          width: size.width,
                          height: size.height)
        text.draw(in: rect, withAttributes: attrs)
    }

    private func baseFitRect() -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let pad: CGFloat = 22
        let avail = bounds.insetBy(dx: pad, dy: pad)
        let scale = min(avail.width / imageSize.width, avail.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }

    func imageFitRect() -> CGRect {
        let base = baseFitRect()
        guard viewZoom > 1.001 else { return base }

        let w = base.width * viewZoom
        let h = base.height * viewZoom
        let center = clampedImageCenter(
            CGPoint(x: base.midX + panOffset.width, y: base.midY + panOffset.height),
            base: base,
            scaledWidth: w,
            scaledHeight: h
        )
        return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }

    private func clampedImageCenter(_ center: CGPoint,
                                    base: CGRect,
                                    scaledWidth: CGFloat,
                                    scaledHeight: CGFloat) -> CGPoint {
        var x = center.x
        var y = center.y

        if scaledWidth >= bounds.width {
            x = min(max(x, bounds.width - scaledWidth / 2), scaledWidth / 2)
        } else {
            x = bounds.midX
        }

        if scaledHeight >= bounds.height {
            y = min(max(y, bounds.height - scaledHeight / 2), scaledHeight / 2)
        } else {
            y = bounds.midY
        }
        return CGPoint(x: x, y: y)
    }

    func resetViewZoom() {
        viewZoom = 1
        panOffset = .zero
        needsDisplay = true
    }

    func displayWatermarkRect() -> CGRect? {
        guard let rect = watermarkRect, imageSize.width > 0 else { return nil }
        return displayImageRect(rect)
    }

    func displayCoordinateBadgeRect() -> CGRect? {
        guard let rect = coordinateBadgeRect, imageSize.width > 0 else { return nil }
        return displayImageRect(rect)
    }

    private func displayImageRect(_ rect: CGRect) -> CGRect {
        let fit = imageFitRect()
        let scale = fit.width / imageSize.width
        return CGRect(x: fit.minX + rect.minX * scale,
                      y: fit.minY + rect.minY * scale,
                      width: rect.width * scale,
                      height: rect.height * scale)
    }

    private func imagePoint(from viewPoint: CGPoint) -> CGPoint {
        let fit = imageFitRect()
        let scale = fit.width / imageSize.width
        return CGPoint(x: (viewPoint.x - fit.minX) / scale,
                       y: (viewPoint.y - fit.minY) / scale)
    }

    private func displayRect(fromImageRect rect: CGRect) -> CGRect {
        let fit = imageFitRect()
        let scale = fit.width / imageSize.width
        return CGRect(x: fit.minX + rect.minX * scale,
                      y: fit.minY + rect.minY * scale,
                      width: rect.width * scale,
                      height: rect.height * scale)
    }

    // MARK: - 裁切交互

    var confirmedCropRect: CGRect? { cropDraftRect }

    func beginCrop(aspect: CGFloat?, existing: CGRect?) {
        cropAspect = aspect
        resetViewZoom()
        if let existing,
           existing.width > 1,
           existing.height > 1,
           CGRect(origin: .zero, size: imageSize).intersection(existing).width > 1 {
            cropDraftRect = existing.intersection(CGRect(origin: .zero, size: imageSize))
        } else {
            cropDraftRect = defaultCropRect(center: nil)
        }
        isCropping = true
        needsDisplay = true
    }

    func setCropAspect(_ aspect: CGFloat?) {
        cropAspect = aspect
        let center = cropDraftRect.map { CGPoint(x: $0.midX, y: $0.midY) }
        cropDraftRect = defaultCropRect(center: center)
        needsDisplay = true
    }

    func endCrop() {
        isCropping = false
        cropDraftRect = nil
        cropDragMode = nil
        needsDisplay = true
    }

    private var effectiveCropAspect: CGFloat {
        if let cropAspect, cropAspect > 0 { return cropAspect }
        return imageSize.width / max(imageSize.height, 1)
    }

    private func defaultCropRect(center: CGPoint?) -> CGRect {
        let a = effectiveCropAspect
        let maxW = imageSize.width * 0.86
        let maxH = imageSize.height * 0.86
        var w = maxW
        var h = w / a
        if h > maxH {
            h = maxH
            w = h * a
        }
        let c = center ?? CGPoint(x: imageSize.width / 2, y: imageSize.height / 2)
        let x = min(max(c.x - w / 2, 0), max(0, imageSize.width - w))
        let y = min(max(c.y - h / 2, 0), max(0, imageSize.height - h))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func drawCropOverlay(in fit: CGRect) {
        guard let draft = cropDraftRect else { return }
        let dr = displayRect(fromImageRect: draft)

        let dimPath = NSBezierPath(rect: fit)
        dimPath.append(NSBezierPath(rect: dr).reversed)
        NSColor(white: 0, alpha: 0.46).setFill()
        dimPath.fill()

        NSColor(calibratedRed: 0.95, green: 0.80, blue: 0.48, alpha: 1).setStroke()
        let border = NSBezierPath(rect: dr)
        border.lineWidth = 1.5
        border.stroke()

        let thirds = NSBezierPath()
        thirds.lineWidth = 0.8
        NSColor(white: 1, alpha: 0.34).setStroke()
        for i in 1...2 {
            let x = dr.minX + dr.width * CGFloat(i) / 3
            thirds.move(to: CGPoint(x: x, y: dr.minY))
            thirds.line(to: CGPoint(x: x, y: dr.maxY))
            let y = dr.minY + dr.height * CGFloat(i) / 3
            thirds.move(to: CGPoint(x: dr.minX, y: y))
            thirds.line(to: CGPoint(x: dr.maxX, y: y))
        }
        thirds.stroke()

        let handleSize: CGFloat = 9
        let handleRects: [CGRect] = [
            CGRect(x: dr.minX - handleSize/2, y: dr.minY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.midX - handleSize/2, y: dr.minY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.maxX - handleSize/2, y: dr.minY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.maxX - handleSize/2, y: dr.midY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.maxX - handleSize/2, y: dr.maxY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.midX - handleSize/2, y: dr.maxY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.minX - handleSize/2, y: dr.maxY - handleSize/2, width: handleSize, height: handleSize),
            CGRect(x: dr.minX - handleSize/2, y: dr.midY - handleSize/2, width: handleSize, height: handleSize)
        ]
        for r in handleRects {
            NSColor.white.setFill()
            NSColor(calibratedRed: 0.72, green: 0.55, blue: 0.22, alpha: 1).setStroke()
            let p = NSBezierPath(ovalIn: r)
            p.lineWidth = 1
            p.fill()
            p.stroke()
        }
    }

    private func cropHandle(at viewPoint: CGPoint) -> CropDragMode? {
        guard let draft = cropDraftRect else { return nil }
        let dr = displayRect(fromImageRect: draft)
        let radius: CGFloat = 13
        let points: [(CropDragMode, CGPoint)] = [
            (.nw, CGPoint(x: dr.minX, y: dr.minY)),
            (.n, CGPoint(x: dr.midX, y: dr.minY)),
            (.ne, CGPoint(x: dr.maxX, y: dr.minY)),
            (.e, CGPoint(x: dr.maxX, y: dr.midY)),
            (.se, CGPoint(x: dr.maxX, y: dr.maxY)),
            (.s, CGPoint(x: dr.midX, y: dr.maxY)),
            (.sw, CGPoint(x: dr.minX, y: dr.maxY)),
            (.w, CGPoint(x: dr.minX, y: dr.midY))
        ]
        for (mode, center) in points {
            if abs(viewPoint.x - center.x) <= radius && abs(viewPoint.y - center.y) <= radius {
                return mode
            }
        }
        return dr.contains(viewPoint) ? .move : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard isCropping, cropDraftRect != nil else {
            super.mouseDown(with: event)
            return
        }
        let viewPoint = convert(event.locationInWindow, from: nil)
        guard let mode = cropHandle(at: viewPoint) else { return }
        cropDragMode = mode
        cropDragStartPoint = imagePoint(from: viewPoint)
        cropDragStartRect = cropDraftRect
    }

    override func mouseDragged(with event: NSEvent) {
        guard isCropping,
              let mode = cropDragMode,
              let startPoint = cropDragStartPoint,
              let startRect = cropDragStartRect else {
            super.mouseDragged(with: event)
            return
        }

        let current = imagePoint(from: convert(event.locationInWindow, from: nil))
        if mode == .move {
            var r = startRect
            r.origin.x += current.x - startPoint.x
            r.origin.y += current.y - startPoint.y
            r.origin.x = min(max(r.minX, 0), max(0, imageSize.width - r.width))
            r.origin.y = min(max(r.minY, 0), max(0, imageSize.height - r.height))
            cropDraftRect = r
        } else {
            cropDraftRect = resizedCrop(mode: mode, start: startRect, to: current)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        cropDragMode = nil
        cropDragStartPoint = nil
        cropDragStartRect = nil
        if isCropping, let rect = cropDraftRect { onCropChanged?(rect) }
    }

    private func resizedCrop(mode: CropDragMode, start: CGRect, to point: CGPoint) -> CGRect {
        let a = effectiveCropAspect
        let minW = min(72, imageSize.width * 0.18, imageSize.height * a)
        let maxW = min(imageSize.width, imageSize.height * a)

        var w: CGFloat
        switch mode {
        case .e, .w:
            let fixedX = mode == .e ? start.minX : start.maxX
            w = max(abs(point.x - fixedX), abs(point.y - start.midY) * a)
        case .n, .s:
            let fixedY = mode == .s ? start.minY : start.maxY
            let proposedH = max(abs(point.y - fixedY), abs(point.x - start.midX) / a)
            w = proposedH * a
        case .nw, .ne, .sw, .se:
            let anchorX = (mode == .nw || mode == .sw) ? start.maxX : start.minX
            let anchorY = (mode == .nw || mode == .ne) ? start.maxY : start.minY
            w = max(abs(point.x - anchorX), abs(point.y - anchorY) * a)
        case .move:
            w = start.width
        }
        w = min(max(w, minW), maxW)
        let h = w / a

        var x: CGFloat
        var y: CGFloat
        switch mode {
        case .nw:
            x = start.maxX - w; y = start.maxY - h
        case .n:
            x = start.midX - w / 2; y = start.maxY - h
        case .ne:
            x = start.minX; y = start.maxY - h
        case .e:
            x = start.minX; y = start.midY - h / 2
        case .se:
            x = start.minX; y = start.minY
        case .s:
            x = start.midX - w / 2; y = start.minY
        case .sw:
            x = start.maxX - w; y = start.minY
        case .w:
            x = start.maxX - w; y = start.midY - h / 2
        case .move:
            x = start.minX; y = start.minY
        }

        x = min(max(x, 0), max(0, imageSize.width - w))
        y = min(max(y, 0), max(0, imageSize.height - h))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // 双指捏合只缩放“照片 + 水印”的预览视图，不改变水印导出尺寸。
    override func magnify(with event: NSEvent) {
        guard !isCropping, imageSize.width > 0, imageSize.height > 0 else { return }
        let location = convert(event.locationInWindow, from: nil)
        let imagePoint = imagePoint(from: location)
        let base = baseFitRect()
        let newZoom = min(max(viewZoom * (1 + event.magnification), 1), 5)
        viewZoom = newZoom

        let displayScale = base.width / imageSize.width * newZoom
        let desiredOrigin = CGPoint(
            x: location.x - imagePoint.x * displayScale,
            y: location.y - imagePoint.y * displayScale
        )
        let desiredCenter = CGPoint(x: desiredOrigin.x + base.width * newZoom / 2,
                                    y: desiredOrigin.y + base.height * newZoom / 2)
        let clamped = clampedImageCenter(desiredCenter,
                                         base: base,
                                         scaledWidth: base.width * newZoom,
                                         scaledHeight: base.height * newZoom)
        panOffset = CGSize(width: clamped.x - base.midX, height: clamped.y - base.midY)
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        guard !isCropping, viewZoom > 1.001 else {
            super.scrollWheel(with: event)
            return
        }
        let base = baseFitRect()
        let w = base.width * viewZoom
        let h = base.height * viewZoom
        let center = clampedImageCenter(
            CGPoint(x: base.midX + panOffset.width + event.scrollingDeltaX,
                    y: base.midY + panOffset.height + event.scrollingDeltaY),
            base: base,
            scaledWidth: w,
            scaledHeight: h
        )
        panOffset = CGSize(width: center.x - base.midX, height: center.y - base.midY)
        needsDisplay = true
    }

    // MARK: 拖入文件

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        layer?.borderWidth = 2
        layer?.borderColor = NSColor(calibratedRed: 0.91, green: 0.77, blue: 0.47, alpha: 1).cgColor
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        layer?.borderWidth = 0
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        layer?.borderWidth = 0
        let pb = sender.draggingPasteboard
        let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        onOpenURLs?(urls)
        return true
    }
}

// MARK: - 通用视图

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class PhotoCellView: NSTableCellView {
    let deleteButton = NSButton()
    var onDelete: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.bezelStyle = .inline
        deleteButton.isBordered = false
        deleteButton.image = NSImage(systemSymbolName: "xmark.circle.fill",
                                     accessibilityDescription: "从列表移除")
        deleteButton.imageScaling = .scaleProportionallyDown
        deleteButton.contentTintColor = NSColor.tertiaryLabelColor
        deleteButton.alphaValue = 0
        deleteButton.toolTip = "从列表移除（不会删除原文件）"
        deleteButton.target = self
        deleteButton.action = #selector(deleteTapped)
        addSubview(deleteButton)

        NSLayoutConstraint.activate([
            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            deleteButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: 18),
            deleteButton.heightAnchor.constraint(equalToConstant: 18)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setDeleteVisible(_ visible: Bool, animated: Bool) {
        let updates = { [weak self] in
            self?.deleteButton.animator().alphaValue = visible ? 1 : 0
        }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.allowsImplicitAnimation = true
                updates()
            }
        } else {
            deleteButton.alphaValue = visible ? 1 : 0
        }
    }

    @objc private func deleteTapped() {
        onDelete?()
    }
}

final class PhotoTableView: NSTableView {
    var onHoveredRowChanged: ((Int?) -> Void)?
    private var hoveredRow: Int? {
        didSet {
            guard oldValue != hoveredRow else { return }
            onHoveredRowChanged?(hoveredRow)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self {
            removeTrackingArea(area)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        updateHover(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hoveredRow = nil
    }

    override func reloadData() {
        super.reloadData()
        DispatchQueue.main.async { [weak self] in
            self?.refreshHoverFromMouseLocation()
        }
    }

    func refreshHoverFromMouseLocation() {
        guard let window else {
            hoveredRow = nil
            return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard bounds.contains(point) else {
            hoveredRow = nil
            return
        }
        let row = row(at: point)
        hoveredRow = row >= 0 ? row : nil
    }

    private func updateHover(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        hoveredRow = row >= 0 ? row : nil
    }
}

// MARK: - GPS 位置选择

final class LocationPickerViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    var onPick: ((GPSLocation) -> Void)?

    private let initialLocation: GPSLocation?
    private let darkMode: Bool
    private var mapItems: [MKMapItem] = []
    private var selectedMapItem: MKMapItem?
    private var currentSearch: MKLocalSearch?

    private let searchField = NSSearchField()
    private let searchButton = NSButton(title: "搜索", target: nil, action: nil)
    private let resultScrollView = NSScrollView()
    private let tableView = NSTableView()
    private let hintLabel = NSTextField(wrappingLabelWithString: "可搜索地点，或直接粘贴“纬度, 经度”（WGS-84）。例如：24.8801, 102.8329")
    private let coordinateField = NSTextField()
    private let confirmButton = NSButton(title: "使用此位置", target: nil, action: nil)

    init(initialLocation: GPSLocation?, darkMode: Bool) {
        self.initialLocation = initialLocation
        self.darkMode = darkMode
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = FlippedView(frame: NSRect(x: 0, y: 0, width: 340, height: 382))
        view.wantsLayer = true
        view.appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        view.layer?.isOpaque = true
        view.layer?.backgroundColor = (darkMode
            ? NSColor(red: 0.106, green: 0.122, blue: 0.153, alpha: 1)
            : NSColor(red: 0.965, green: 0.965, blue: 0.973, alpha: 1)).cgColor
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        searchField.placeholderString = "搜索地点，或直接输入纬度, 经度"
        searchField.font = .systemFont(ofSize: 12)
        searchField.target = self
        searchField.action = #selector(runSearch)
        searchField.sendsSearchStringImmediately = false

        searchButton.bezelStyle = .rounded
        searchButton.controlSize = .regular
        searchButton.contentTintColor = .labelColor
        searchButton.attributedTitle = NSAttributedString(
            string: "搜索",
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: darkMode ? NSColor.white : NSColor.black
            ]
        )
        searchButton.target = self
        searchButton.action = #selector(runSearch)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("LocationColumn"))
        column.width = 300
        tableView.addTableColumn(column)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.headerView = nil
        tableView.rowHeight = 44
        tableView.style = .plain
        tableView.backgroundColor = .clear
        tableView.target = self
        tableView.doubleAction = #selector(confirmSelection)
        resultScrollView.documentView = tableView
        resultScrollView.hasVerticalScroller = true
        resultScrollView.drawsBackground = false

        hintLabel.font = .systemFont(ofSize: 10.5)
        hintLabel.textColor = darkMode ? NSColor(white: 0.62, alpha: 1) : NSColor(white: 0.38, alpha: 1)
        hintLabel.lineBreakMode = .byWordWrapping

        coordinateField.font = .systemFont(ofSize: 12)
        coordinateField.placeholderString = "纬度, 经度"
        coordinateField.stringValue = initialLocation?.coordinateText ?? ""
        coordinateField.target = self
        coordinateField.action = #selector(confirmSelection)

        confirmButton.bezelStyle = .rounded
        confirmButton.keyEquivalent = "\r"
        confirmButton.font = .systemFont(ofSize: 12, weight: .medium)
        confirmButton.target = self
        confirmButton.action = #selector(confirmSelection)

        for v in [searchField, searchButton, resultScrollView, hintLabel, coordinateField, confirmButton] {
            view.addSubview(v)
        }
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let x: CGFloat = 16
        let w = view.bounds.width - 32
        searchField.frame = CGRect(x: x, y: 16, width: w - 64, height: 28)
        searchButton.frame = CGRect(x: x + w - 56, y: 16, width: 56, height: 28)
        resultScrollView.frame = CGRect(x: x, y: 54, width: w, height: 188)
        hintLabel.frame = CGRect(x: x, y: 250, width: w, height: 34)
        coordinateField.frame = CGRect(x: x, y: 292, width: w, height: 28)
        confirmButton.frame = CGRect(x: x, y: 332, width: w, height: 32)
    }

    private func parseCoordinate(_ raw: String) -> (latitude: Double, longitude: Double)? {
        let normalized = raw
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "；", with: ",")
            .replacingOccurrences(of: ";", with: ",")
        let parts = normalized.split(separator: ",").map(String.init)
        guard parts.count >= 2,
              let lat = Double(parts[0]),
              let lon = Double(parts[1]),
              (-90...90).contains(lat),
              (-180...180).contains(lon) else { return nil }
        return (lat, lon)
    }

    @objc private func runSearch() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        if let coordinate = parseCoordinate(query) {
            coordinateField.stringValue = String(format: "%.6f, %.6f",
                                                 coordinate.latitude,
                                                 coordinate.longitude)
            hintLabel.stringValue = "已识别手动坐标，点击“使用此位置”确认。"
            confirmSelection()
            return
        }

        currentSearch?.cancel()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]

        let search = MKLocalSearch(request: request)
        currentSearch = search
        search.start { [weak self] response, error in
            guard let self else { return }
            DispatchQueue.main.async {
                self.mapItems = response?.mapItems ?? []
                self.selectedMapItem = nil
                self.tableView.reloadData()
                if error != nil, self.mapItems.isEmpty {
                    self.hintLabel.stringValue = "地点搜索暂不可用；可在下方直接输入“纬度, 经度”后确认。"
                } else if self.mapItems.isEmpty {
                    self.hintLabel.stringValue = "没有找到相关地点，可直接输入“纬度, 经度”。"
                } else {
                    self.hintLabel.stringValue = "单击结果填入坐标，双击或点击按钮确认。"
                }
            }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { mapItems.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("LocationCell")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? {
            let c = NSTableCellView()
            c.identifier = id
            let text = NSTextField(labelWithString: "")
            text.font = .systemFont(ofSize: 11.5)
            text.lineBreakMode = .byTruncatingTail
            text.maximumNumberOfLines = 2
            c.addSubview(text)
            c.textField = text
            return c
        }()

        let item = mapItems[row]
        let place = item.placemark
        let subtitle = [place.locality, place.administrativeArea, place.country]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        cell.textField?.stringValue = "\(item.name ?? "未知地点")\n\(subtitle)"
        cell.textField?.textColor = darkMode ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.12, alpha: 1)
        cell.textField?.frame = CGRect(x: 8, y: 4, width: tableView.bounds.width - 24, height: 36)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard mapItems.indices.contains(row) else { return }
        let item = mapItems[row]
        selectedMapItem = item
        let c = item.placemark.coordinate
        coordinateField.stringValue = String(format: "%.6f, %.6f", c.latitude, c.longitude)
    }

    @objc private func confirmSelection() {
        guard let coordinate = parseCoordinate(coordinateField.stringValue) else {
            hintLabel.stringValue = "坐标格式不正确。请输入：纬度, 经度，例如 24.8801, 102.8329"
            coordinateField.becomeFirstResponder()
            return
        }

        let name = selectedMapItem?.name
        onPick?(GPSLocation(latitude: coordinate.latitude,
                            longitude: coordinate.longitude,
                            name: name))
    }
}

// MARK: - 功能模块卡片

final class ModuleCardView: NSView {
    override var isFlipped: Bool { true }
    let headerButton = NSButton()
    let titleLabel = NSTextField(labelWithString: "")
    let summaryLabel = NSTextField(labelWithString: "")
    let infoButton = NSButton()
    let toggle = NSSwitch()
    let contentContainer = FlippedView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 1

        headerButton.isBordered = false
        headerButton.title = ""
        headerButton.setButtonType(.momentaryChange)

        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        summaryLabel.font = .systemFont(ofSize: 10.5)
        summaryLabel.lineBreakMode = .byTruncatingTail

        infoButton.isBordered = false
        infoButton.controlSize = .small
        infoButton.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "模块说明")
        infoButton.contentTintColor = .secondaryLabelColor
        toggle.controlSize = .small

        addSubview(contentContainer)
        addSubview(headerButton)
        addSubview(titleLabel)
        addSubview(summaryLabel)
        addSubview(infoButton)
        addSubview(toggle)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 主控制器

final class MainViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private static let baseUsageHint = "支持 JPG、HEIC/HEIF，可导入文件或整个文件夹；默认保留 EXIF，可勾选清除隐私元数据。"

    private let listWidth: CGFloat = 178
    private let panelWidth: CGFloat = 320

    private let preview = PreviewView()
    private let sidebar = FlippedView()
    private let listTitleLabel = NSTextField(labelWithString: "照片列表")
    private let listScrollView = NSScrollView()
    private let tableView = PhotoTableView()

    private let chooseButton = NSButton(title: "添加照片 / 文件夹", target: nil, action: nil)
    private let exportButton = NSButton(title: "导出当前照片", target: nil, action: nil)
    private let batchButton = NSButton(title: "导出全部照片", target: nil, action: nil)
    private let cropButton = NSButton(title: "裁切图片", target: nil, action: nil)
    private let rotateButton = NSButton(title: "旋转90°", target: nil, action: nil)
    private let mirrorButton = NSButton(title: "镜像翻转", target: nil, action: nil)
    private let resetEditButton = NSButton(title: "重置", target: nil, action: nil)
    private let cropRatioLabel = NSTextField(labelWithString: "裁切比例：")
    private let cropRatioPopup = NSPopUpButton(title: "", target: nil, action: nil)
    private let cropConfirmButton = NSButton(title: "确认裁切", target: nil, action: nil)
    private let cropCancelButton = NSButton(title: "取消", target: nil, action: nil)
    private var isCroppingUI = false
    private let moduleScrollView = NSScrollView()
    private let moduleDocumentView = FlippedView()
    private let actionCard = FlippedView()
    private let saveLocationLabel = NSTextField(labelWithString: "")
    private let changeFolderButton = NSButton(title: "更改目录", target: nil, action: nil)
    private let resetFolderButton = NSButton(title: "恢复默认路径", target: nil, action: nil)
    private let namingLabel = NSTextField(labelWithString: "命名后缀")
    private let namingField = NSTextField()
    private let resetNamingButton = NSButton(title: "恢复默认命名", target: nil, action: nil)
    private let overwriteCheckbox = NSButton(checkboxWithTitle: "覆盖原图（不生成副本）", target: nil, action: nil)
    private let privacyCheckbox = NSButton(checkboxWithTitle: "清除隐私元数据", target: nil, action: nil)
    private let gpsButton = NSButton(title: "选择定位", target: nil, action: nil)
    private let coordinateWatermarkCheckbox = NSButton(checkboxWithTitle: "添加经纬度水印", target: nil, action: nil)
    private let watermarkCard = ModuleCardView()
    private let editCard = ModuleCardView()
    private let gpsCard = ModuleCardView()
    private let themeSegment = NSSegmentedControl(labels: ["跟随系统", "深色", "浅色"], trackingMode: .selectOne, target: nil, action: nil)
    private let versionLabel = NSTextField(labelWithString: "v\(appVersion)")
    private let fileLabel = NSTextField(labelWithString: "分辨率：—")
    private let wmLabel = NSTextField(labelWithString: "水印选择：")
    private let wmPopup = NSPopUpButton(title: "", target: nil, action: nil)
    private let watermarkLibraryButton = NSButton(title: "水印库", target: nil, action: nil)
    private let scaleLabel = NSTextField(labelWithString: "水印缩放：")
    private let scaleValueLabel = NSTextField(labelWithString: "100%")
    private let scaleSlider = NSSlider(value: 100, minValue: 45, maxValue: 180, target: nil, action: nil)
    private let positionLabel = NSTextField(labelWithString: "位置预设：")
    private let topButton = NSButton(title: "顶部", target: nil, action: nil)
    private let centerButton = NSButton(title: "居中", target: nil, action: nil)
    private let bottomButton = NSButton(title: "底部", target: nil, action: nil)
    private let finePositionLabel = NSTextField(labelWithString: "精调0.5%：")
    private let leftButton = NSButton(title: "←", target: nil, action: nil)
    private let upButton = NSButton(title: "↑", target: nil, action: nil)
    private let downButton = NSButton(title: "↓", target: nil, action: nil)
    private let rightButton = NSButton(title: "→", target: nil, action: nil)
    private let hintLabel = NSTextField(wrappingLabelWithString: MainViewController.baseUsageHint)
    private let statusLabel = NSTextField(wrappingLabelWithString: "")

    private var items: [PhotoItem] = []
    private var selectedIndex: Int?
    private var hasselbladImportUnlocked = false
    private var versionClickCount = 0
    private var versionClickResetWorkItem: DispatchWorkItem?
    private var watermarkID: String = WatermarkStore.shared.selectedID
    private var watermarkLibraryWindowController: WatermarkLibraryWindowController?
    private var isBatchProcessing = false
    private var themeMode: ThemeMode = {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "watermarkTool.theme.mode"),
           let mode = ThemeMode(rawValue: raw) {
            return mode
        }
        if let isDark = defaults.object(forKey: "watermarkTool.theme.dark") as? Bool {
            return isDark ? .dark : .light
        }
        return .system
    }()
    private var isDarkTheme: Bool {
        switch themeMode {
        case .dark:
            return true
        case .light:
            return false
        case .system:
            return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private let outputSourceKey = "watermarkTool.output.useSourceDirectory"
    private let outputPathKey = "watermarkTool.output.customPath"
    private let outputBookmarkKey = "watermarkTool.output.customBookmark"
    private let outputSuffixKey = "watermarkTool.output.nameSuffix"
    private let defaultOutputSuffix = "_2027"
    private let gpsLatitudeKey = "watermarkTool.gps.latitude"
    private let gpsLongitudeKey = "watermarkTool.gps.longitude"
    private let gpsNameKey = "watermarkTool.gps.name"
    private let gpsCoordinateOverlayKey = "watermarkTool.gps.coordinateOverlay"
    private let stripPrivacyMetadataKey = "watermarkTool.export.stripPrivacyMetadata"

    // 三大模块每次启动默认关闭；模块内参数和上次坐标仍保留。
    private var watermarkModuleEnabled = false
    private var editModuleEnabled = false
    private var gpsModuleEnabled = false
    private lazy var coordinateOverlayEnabled = UserDefaults.standard.bool(forKey: gpsCoordinateOverlayKey)
    private lazy var outputSuffix: String = {
        let stored = UserDefaults.standard.string(forKey: outputSuffixKey)
        return stored?.isEmpty == false ? stored! : defaultOutputSuffix
    }()
    private var watermarkCardExpanded = false
    private var editCardExpanded = false
    private var gpsCardExpanded = false
    private var overwriteOriginal = false
    private lazy var stripPrivacyMetadata = UserDefaults.standard.bool(forKey: stripPrivacyMetadataKey)
    private lazy var gpsLocation: GPSLocation? = {
        let d = UserDefaults.standard
        guard let lat = d.object(forKey: gpsLatitudeKey) as? Double,
              let lon = d.object(forKey: gpsLongitudeKey) as? Double else { return nil }
        return GPSLocation(latitude: lat, longitude: lon, name: d.string(forKey: gpsNameKey))
    }()
    private lazy var useSourceOutputDirectory: Bool = {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: outputSourceKey) as? Bool ?? true
    }()
    private lazy var customOutputDirectory: URL? = loadCustomOutputDirectory()

    private var hoveredRow: Int?
    private var deleteKeyMonitor: Any?
    private var appearanceObserver: NSKeyValueObservation?
    private var previewLoadToken = UUID()
    private let thumbnailCache = NSCache<NSURL, NSImage>()
    private var loadingThumbnails = Set<URL>()
    private let thumbnailQueue = DispatchQueue(label: "com.local.watermark.thumbnails", qos: .utility)

    private var selectedItem: PhotoItem? {
        guard let i = selectedIndex, items.indices.contains(i) else { return nil }
        return items[i]
    }

    override func loadView() {
        view = FlippedView(frame: NSRect(x: 0, y: 0, width: 1360, height: 860))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(red: 0.067, green: 0.075, blue: 0.094, alpha: 1).cgColor
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        thumbnailCache.countLimit = 200
        setupUI()
        setupActions()
        installDeleteKeyMonitor()
        appearanceObserver = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            guard let self, self.themeMode == .system else { return }
            DispatchQueue.main.async { self.applyTheme() }
        }
        applyTheme()
        refreshWatermarkPopup()
        updateOutputLocationUI()
        updateGPSUI()
        showEmptyState()
        updateControls()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let b = view.bounds

        sidebar.isHidden = false
        sidebar.frame = CGRect(x: 0, y: 0, width: listWidth, height: b.height)
        listTitleLabel.frame = CGRect(x: 14, y: 16, width: listWidth - 28, height: 20)
        listScrollView.frame = CGRect(x: 8, y: 44, width: listWidth - 16, height: b.height - 52)

        preview.frame = CGRect(x: listWidth, y: 0,
                               width: b.width - listWidth - panelWidth, height: b.height)
        updateListChrome()
        layoutPanel()
    }

    private func setupUI() {
        preview.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(preview)
        preview.onOpenURLs = { [weak self] urls in self?.importURLs(urls) }

        sidebar.wantsLayer = true
        sidebar.layer?.backgroundColor = NSColor(red: 0.086, green: 0.098, blue: 0.125, alpha: 1).cgColor
        view.addSubview(sidebar)

        listTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        listTitleLabel.textColor = NSColor(white: 0.78, alpha: 1)
        sidebar.addSubview(listTitleLabel)

        tableView.rowHeight = 58
        tableView.headerView = nil
        tableView.style = .plain
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.gridStyleMask = []
        tableView.gridColor = .clear
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .regular
        tableView.usesAutomaticRowHeights = false
        let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("PhotoColumn"))
        tableColumn.width = listWidth - 20
        tableColumn.minWidth = listWidth - 20
        tableColumn.maxWidth = listWidth - 20
        tableColumn.resizingMask = []
        tableView.addTableColumn(tableColumn)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.onHoveredRowChanged = { [weak self] row in
            self?.hoveredRow = row
            self?.updateVisibleDeleteButtons()
        }
        tableView.frame = CGRect(x: 0, y: 0, width: listWidth - 16, height: 100)
        tableView.autoresizingMask = [.width]
        listScrollView.documentView = tableView
        listScrollView.hasVerticalScroller = true
        listScrollView.hasHorizontalScroller = false
        listScrollView.autohidesScrollers = true
        listScrollView.drawsBackground = false
        sidebar.addSubview(listScrollView)

        let panel = FlippedView()
        panel.identifier = NSUserInterfaceItemIdentifier("panel")
        panel.wantsLayer = true
        panel.layer?.backgroundColor = NSColor(red: 0.106, green: 0.122, blue: 0.153, alpha: 1).cgColor
        view.addSubview(panel)

        moduleScrollView.drawsBackground = false
        moduleScrollView.hasVerticalScroller = true
        moduleScrollView.hasHorizontalScroller = false
        moduleScrollView.autohidesScrollers = true
        moduleScrollView.documentView = moduleDocumentView
        panel.addSubview(moduleScrollView)

        actionCard.wantsLayer = true
        actionCard.layer?.cornerRadius = 10
        panel.addSubview(actionCard)

        let labels = [fileLabel, wmLabel, scaleLabel, scaleValueLabel, positionLabel,
                      finePositionLabel, cropRatioLabel, saveLocationLabel, namingLabel,
                      hintLabel, statusLabel, versionLabel]
        for label in labels {
            label.textColor = NSColor(white: 0.72, alpha: 1)
            label.font = .systemFont(ofSize: 12)
            label.lineBreakMode = .byWordWrapping
            label.maximumNumberOfLines = 0
        }
        moduleDocumentView.addSubview(fileLabel)
        watermarkCard.contentContainer.addSubview(wmLabel)
        watermarkCard.contentContainer.addSubview(scaleLabel)
        watermarkCard.contentContainer.addSubview(scaleValueLabel)
        watermarkCard.contentContainer.addSubview(positionLabel)
        watermarkCard.contentContainer.addSubview(finePositionLabel)
        editCard.contentContainer.addSubview(cropRatioLabel)
        actionCard.addSubview(saveLocationLabel)
        actionCard.addSubview(namingLabel)
        actionCard.addSubview(namingField)
        actionCard.addSubview(resetNamingButton)
        panel.addSubview(hintLabel)
        panel.addSubview(statusLabel)
        panel.addSubview(versionLabel)
        fileLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        fileLabel.textColor = NSColor(white: 0.58, alpha: 1)
        for formLabel in [wmLabel, scaleLabel, positionLabel, finePositionLabel, cropRatioLabel] {
            formLabel.alignment = .right
        }
        scaleValueLabel.textColor = NSColor(white: 0.62, alpha: 1)
        hintLabel.textColor = NSColor(white: 0.56, alpha: 1)
        hintLabel.font = .systemFont(ofSize: 11.5)
        statusLabel.font = .systemFont(ofSize: 11.5)
        statusLabel.maximumNumberOfLines = 2
        statusLabel.lineBreakMode = .byTruncatingTail
        saveLocationLabel.font = .systemFont(ofSize: 11)
        saveLocationLabel.lineBreakMode = .byTruncatingMiddle
        saveLocationLabel.maximumNumberOfLines = 1
        saveLocationLabel.textColor = NSColor(white: 0.56, alpha: 1)
        versionLabel.font = .systemFont(ofSize: 10.5)
        versionLabel.alignment = .right
        versionLabel.isSelectable = false
        let versionClickGesture = NSClickGestureRecognizer(target: self, action: #selector(handleVersionClick))
        versionLabel.addGestureRecognizer(versionClickGesture)

        moduleDocumentView.addSubview(chooseButton)
        moduleDocumentView.addSubview(watermarkCard)
        moduleDocumentView.addSubview(editCard)
        moduleDocumentView.addSubview(gpsCard)

        for control in [wmPopup, watermarkLibraryButton, scaleSlider,
                        topButton, centerButton, bottomButton,
                        leftButton, upButton, downButton, rightButton] {
            watermarkCard.contentContainer.addSubview(control)
        }
        for control in [cropButton, rotateButton, mirrorButton, resetEditButton,
                        cropRatioPopup, cropConfirmButton, cropCancelButton] {
            editCard.contentContainer.addSubview(control)
        }
        gpsCard.contentContainer.addSubview(gpsButton)
        gpsCard.contentContainer.addSubview(coordinateWatermarkCheckbox)

        for control in [changeFolderButton, resetFolderButton, namingField, resetNamingButton,
                        overwriteCheckbox, privacyCheckbox, exportButton, batchButton] {
            actionCard.addSubview(control)
        }
        panel.addSubview(themeSegment)

        for button in [chooseButton, exportButton, batchButton,
                       cropButton, rotateButton, mirrorButton, resetEditButton,
                       cropConfirmButton, cropCancelButton] {
            button.bezelStyle = .rounded
            button.controlSize = .regular
            button.font = .systemFont(ofSize: 11.5, weight: .medium)
        }
        for button in [changeFolderButton, resetFolderButton, resetNamingButton, gpsButton,
                       watermarkLibraryButton] {
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.font = .systemFont(ofSize: 11, weight: .medium)
        }
        namingLabel.font = .systemFont(ofSize: 11)
        namingLabel.textColor = NSColor(white: 0.56, alpha: 1)
        namingField.font = .systemFont(ofSize: 11.5)
        namingField.controlSize = .small
        namingField.placeholderString = "默认 \(defaultOutputSuffix)"
        namingField.stringValue = outputSuffix
        namingField.toolTip = "导出文件名会追加此后缀，例如 B0012051\(defaultOutputSuffix).jpg"
        namingField.delegate = self
        overwriteCheckbox.font = .systemFont(ofSize: 11.5)
        overwriteCheckbox.controlSize = .small
        overwriteCheckbox.attributedTitle = NSAttributedString(
            string: "覆盖原图（仅 JPG；HEIC 会导出 JPG 副本）",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.systemRed
            ]
        )
        privacyCheckbox.font = .systemFont(ofSize: 11.5, weight: .medium)
        privacyCheckbox.controlSize = .small
        privacyCheckbox.state = stripPrivacyMetadata ? .on : .off
        privacyCheckbox.toolTip = "导出时移除原 GPS、相机/镜头序列号、机型备注、作者/软件信息和 XMP；若本次手动写入新 GPS，则保留新坐标。"
        gpsButton.lineBreakMode = .byTruncatingMiddle
        gpsButton.cell?.truncatesLastVisibleLine = true
        coordinateWatermarkCheckbox.font = .systemFont(ofSize: 11.5, weight: .medium)
        batchButton.keyEquivalent = "\r"
        cropRatioLabel.font = .systemFont(ofSize: 12)
        cropRatioPopup.font = .systemFont(ofSize: 12)
        cropRatioPopup.addItems(withTitles: ["等比例", "16:9", "4:3", "3:2", "1:1", "9:16"])
        cropRatioPopup.selectItem(at: 0)
        setCropControlsHidden(true)
        themeSegment.segmentDistribution = .fillEqually
        themeSegment.controlSize = .small
        themeSegment.font = .systemFont(ofSize: 10.5, weight: .medium)

        configureModuleCards()
    }

    private func configureModuleCards() {
        let configs: [(ModuleCardView, String, String, String)] = [
            (watermarkCard, "添加水印", "选择水印、缩放和位置", "开启后为导出的照片绘制水印；可调整缩放、预设位置和精细偏移。关闭后导出不包含水印。"),
            (editCard, "图片编辑（基础）", "旋转、镜像和裁切", "开启后可旋转、镜像或裁切照片。编辑只作用于导出结果，不会直接修改原图；若同时开启覆盖原图则会替换原文件。"),
            (gpsCard, "写入 GPS 位置", "为导出照片写入位置", "开启并选择坐标后，导出的 JPG 会写入 GPS；勾选“添加经纬度水印”可在照片底部显示坐标，该水印与图片水印互斥。关闭模块时不新增或覆盖位置，原照片已有 GPS 会保留。")
        ]

        for (card, title, summary, info) in configs {
            card.titleLabel.stringValue = title
            card.summaryLabel.stringValue = summary
            card.headerButton.target = self
            card.headerButton.action = #selector(moduleHeaderClicked(_:))
            card.infoButton.target = self
            card.infoButton.action = #selector(showModuleInfo(_:))
            card.infoButton.toolTip = info
            card.infoButton.tag = configs.firstIndex { $0.0 === card } ?? 0
            card.toggle.target = self
            card.toggle.action = #selector(moduleSwitchChanged(_:))
        }
        watermarkCard.headerButton.tag = 0
        watermarkCard.toggle.tag = 0
        editCard.headerButton.tag = 1
        editCard.toggle.tag = 1
        gpsCard.headerButton.tag = 2
        gpsCard.toggle.tag = 2
    }

    @objc private func showModuleInfo(_ sender: NSButton) {
        let text: String
        switch sender.tag {
        case 0: text = "开启后为导出的照片绘制水印；可调整缩放、预设位置和精细偏移。关闭后导出不包含水印。"
        case 1: text = "开启后可旋转、镜像或裁切照片。编辑只作用于导出结果，不会直接修改原图；若同时开启覆盖原图则会替换原文件。"
        default: text = "开启并选择坐标后，导出的 JPG 会写入 GPS；勾选“添加经纬度水印”后，还会在照片底部绘制经纬度信息。关闭模块时不新增或覆盖位置，原照片已有 GPS 会保留。"
        }

        let controller = NSViewController()
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11.5)
        label.textColor = .labelColor
        label.frame = NSRect(x: 12, y: 10, width: 240, height: 90)
        let view = FlippedView(frame: NSRect(x: 0, y: 0, width: 264, height: 110))
        view.addSubview(label)
        controller.view = view

        let popover = NSPopover()
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY)
    }

    @objc private func moduleHeaderClicked(_ sender: NSButton) {
        toggleModuleCard(sender.tag)
    }

    @objc private func moduleSwitchChanged(_ sender: NSSwitch) {
        switch sender.tag {
        case 0:
            let wantsEnabled = sender.state == .on
            if wantsEnabled && activeCoordinateOverlayEnabled && !confirmReplacingCoordinateWithWatermark() {
                sender.state = .off
                syncModuleSwitches()
                return
            }
            watermarkModuleEnabled = wantsEnabled
            watermarkCardExpanded = watermarkModuleEnabled
            if watermarkModuleEnabled {
                disableCoordinateOverlayForWatermark()
            }
        case 1:
            applyEditModuleState(sender.state == .on)
        default:
            gpsModuleEnabled = sender.state == .on
            gpsCardExpanded = gpsModuleEnabled
            if gpsModuleEnabled { handleGPSModuleEnabled() }
        }
        refreshPreviewAfterModuleChange()
        updateModuleCards()
        updateControls()
        view.needsLayout = true
    }

    private func applyEditModuleState(_ enabled: Bool) {
        if editModuleEnabled != enabled {
            items.forEach { storeActiveWatermarkLayout(for: $0) }
            editModuleEnabled = enabled
            items.forEach { restoreActiveWatermarkLayout(for: $0) }
        }
        editCardExpanded = enabled
        if !enabled && isCroppingUI {
            cancelCrop()
        }
    }

    private func toggleModuleCard(_ index: Int) {
        let enabled: Bool
        switch index {
        case 0:
            if !watermarkModuleEnabled {
                if activeCoordinateOverlayEnabled && !confirmReplacingCoordinateWithWatermark() {
                    syncModuleSwitches()
                    return
                }
                watermarkModuleEnabled = true
                watermarkCardExpanded = true
                disableCoordinateOverlayForWatermark()
            } else {
                watermarkCardExpanded.toggle()
            }
            enabled = watermarkModuleEnabled
        case 1:
            if !editModuleEnabled {
                applyEditModuleState(true)
            } else {
                editCardExpanded.toggle()
            }
            enabled = editModuleEnabled
        default:
            if !gpsModuleEnabled {
                gpsModuleEnabled = true
                gpsCardExpanded = true
                handleGPSModuleEnabled()
            } else {
                gpsCardExpanded.toggle()
            }
            enabled = gpsModuleEnabled
        }
        _ = enabled
        syncModuleSwitches()
        updateModuleCards()
        updateControls()
        view.needsLayout = true
    }

    private func syncModuleSwitches() {
        watermarkCard.toggle.state = watermarkModuleEnabled ? .on : .off
        editCard.toggle.state = editModuleEnabled ? .on : .off
        gpsCard.toggle.state = gpsModuleEnabled ? .on : .off
    }

    private func updateModuleCards() {
        let states: [(ModuleCardView, Bool, Bool, String)] = [
            (watermarkCard, watermarkModuleEnabled, watermarkCardExpanded,
             watermarkModuleEnabled ? "已开启 · 可调整水印样式与位置" : "关闭 · 导出不添加水印"),
            (editCard, editModuleEnabled, editCardExpanded,
             editModuleEnabled ? "已开启 · 旋转、镜像或裁切" : "关闭 · 不应用图片编辑"),
            (gpsCard, gpsModuleEnabled, gpsCardExpanded,
             gpsModuleEnabled ? (gpsLocation?.displayText ?? "请选择坐标") : "关闭 · 保留原位置信息")
        ]

        for (card, enabled, expanded, summary) in states {
            card.summaryLabel.stringValue = summary
            card.contentContainer.isHidden = !expanded
            card.layer?.backgroundColor = NSColor(calibratedWhite: isDarkTheme ? (enabled ? 0.145 : 0.115) : (enabled ? 0.985 : 0.945), alpha: 1).cgColor
            card.layer?.borderColor = (enabled ? NSColor.controlAccentColor.withAlphaComponent(0.45) : NSColor.separatorColor).cgColor
            card.titleLabel.textColor = enabled ? (isDarkTheme ? NSColor.white : NSColor(white: 0.08, alpha: 1)) : NSColor.secondaryLabelColor
            card.summaryLabel.textColor = NSColor.tertiaryLabelColor
            card.toggle.isEnabled = !isBatchProcessing
        }
    }

    private func layoutPanel() {
        guard let panel = view.subviews.first(where: { $0.identifier?.rawValue == "panel" }) else { return }
        let b = view.bounds
        panel.frame = CGRect(x: b.width - panelWidth, y: 0, width: panelWidth, height: b.height)

        let outerX: CGFloat = 14
        let outerW = panelWidth - 28
        let innerX: CGFloat = 12
        let contentW = outerW - innerX * 2
        let rowGap: CGFloat = 8

        let themeW: CGFloat = 176
        let themeH: CGFloat = 22
        let barY = b.height - 14 - themeH
        themeSegment.frame = CGRect(x: outerX + 2, y: barY, width: themeW, height: themeH)
        let versionW: CGFloat = 52
        versionLabel.frame = CGRect(x: outerX + outerW - versionW,
                                    y: barY + 4,
                                    width: versionW,
                                    height: 14)

        hintLabel.preferredMaxLayoutWidth = outerW
        statusLabel.preferredMaxLayoutWidth = outerW
        let hintH = min(38, ceil(hintLabel.sizeThatFits(NSSize(width: outerW, height: .greatestFiniteMagnitude)).height))
        // 固定预留两行状态高度，避免点击“恢复默认命名”等操作后底部按钮整体上移。
        let statusH: CGFloat = 34

        let actionH: CGFloat = 169
        let actionY = barY - 10 - hintH - 6 - statusH - 6 - actionH
        actionCard.frame = CGRect(x: outerX, y: actionY, width: outerW, height: actionH)
        actionCard.layer?.backgroundColor = (isDarkTheme
            ? NSColor(calibratedWhite: 0.135, alpha: 1)
            : NSColor(calibratedWhite: 0.975, alpha: 1)).cgColor
        actionCard.layer?.borderWidth = 1
        actionCard.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(isDarkTheme ? 0.55 : 0.7).cgColor
        layoutActionCard(width: outerW, innerX: innerX, contentW: contentW, gap: rowGap)

        let statusY = actionY + actionH + 8
        statusLabel.frame = CGRect(x: outerX + 2, y: statusY, width: outerW, height: statusH)
        let hintY = statusY + statusH + 6
        hintLabel.frame = CGRect(x: outerX + 2, y: hintY, width: outerW, height: hintH)

        let scrollY: CGFloat = 12
        let scrollH = max(120, actionY - 12 - scrollY)
        moduleScrollView.frame = CGRect(x: 0, y: scrollY, width: panelWidth, height: scrollH)

        var y: CGFloat = 6
        chooseButton.frame = CGRect(x: outerX, y: y, width: outerW, height: 36)
        y += 44
        fileLabel.frame = CGRect(x: outerX + 2, y: y, width: outerW - 4, height: 16)
        y += 24

        y = layoutModuleCard(watermarkCard,
                             y: y,
                             outerX: outerX,
                             outerW: outerW,
                             innerX: innerX,
                             contentW: contentW,
                             gap: rowGap,
                             expanded: watermarkCardExpanded,
                             contentHeight: 132) { cx, cy, cw in
            let labelW: CGFloat = 76
            let controlX = cx + labelW + 8
            let controlW = cw - labelW - 8

            wmLabel.frame = CGRect(x: cx, y: cy + 6, width: labelW, height: 18)
            let libraryButtonW: CGFloat = 52
            let popupW = controlW - libraryButtonW - 6
            wmPopup.frame = CGRect(x: controlX, y: cy, width: popupW, height: 28)
            watermarkLibraryButton.frame = CGRect(x: controlX + popupW + 6,
                                                  y: cy + 1,
                                                  width: libraryButtonW,
                                                  height: 26)

            scaleLabel.frame = CGRect(x: cx, y: cy + 40, width: labelW, height: 18)
            scaleValueLabel.frame = CGRect(x: controlX, y: cy + 40, width: 42, height: 18)
            scaleSlider.frame = CGRect(x: controlX + 44,
                                       y: cy + 38,
                                       width: controlW - 44,
                                       height: 20)

            positionLabel.frame = CGRect(x: cx, y: cy + 73, width: labelW, height: 20)
            let positionGap: CGFloat = 8
            let positionButtonW = (controlW - positionGap * 2) / 3
            topButton.frame = CGRect(x: controlX, y: cy + 68, width: positionButtonW, height: 28)
            centerButton.frame = CGRect(x: controlX + positionButtonW + positionGap,
                                         y: cy + 68,
                                         width: positionButtonW,
                                         height: 28)
            bottomButton.frame = CGRect(x: controlX + (positionButtonW + positionGap) * 2,
                                         y: cy + 68,
                                         width: positionButtonW,
                                         height: 28)

            finePositionLabel.frame = CGRect(x: cx, y: cy + 107, width: labelW, height: 20)
            let nudgeButtonW = (controlW - positionGap * 3) / 4
            let nudgeButtons = [leftButton, upButton, downButton, rightButton]
            for (index, button) in nudgeButtons.enumerated() {
                button.frame = CGRect(x: controlX + CGFloat(index) * (nudgeButtonW + positionGap),
                                      y: cy + 102,
                                      width: nudgeButtonW,
                                      height: 28)
            }
        }

        y = layoutModuleCard(editCard,
                             y: y,
                             outerX: outerX,
                             outerW: outerW,
                             innerX: innerX,
                             contentW: contentW,
                             gap: rowGap,
                             expanded: editCardExpanded,
                             contentHeight: isCroppingUI ? 82 : 44) { cx, cy, cw in
            if isCroppingUI {
                let labelW: CGFloat = 76
                let controlX = cx + labelW + 8
                cropRatioLabel.frame = CGRect(x: cx, y: cy + 6, width: labelW, height: 18)
                cropRatioPopup.frame = CGRect(x: controlX, y: cy, width: cw - labelW - 8, height: 28)
                let actionY: CGFloat = 42
                let actionW = (cw - rowGap) / 2
                cropConfirmButton.frame = CGRect(x: cx, y: cy + actionY, width: actionW, height: 28)
                cropCancelButton.frame = CGRect(x: cx + actionW + rowGap,
                                                y: cy + actionY,
                                                width: actionW,
                                                height: 28)
            } else {
                let buttonCount: CGFloat = 4
                let buttonW = (cw - rowGap * (buttonCount - 1)) / buttonCount
                let editButtons = [cropButton, rotateButton, mirrorButton, resetEditButton]
                for (index, button) in editButtons.enumerated() {
                    button.frame = CGRect(x: cx + CGFloat(index) * (buttonW + rowGap),
                                          y: cy + 6,
                                          width: buttonW,
                                          height: 30)
                }
            }
        }

        y = layoutModuleCard(gpsCard,
                             y: y,
                             outerX: outerX,
                             outerW: outerW,
                             innerX: innerX,
                             contentW: contentW,
                             gap: rowGap,
                             expanded: gpsCardExpanded,
                             contentHeight: 52) { cx, cy, cw in
            gpsButton.frame = CGRect(x: cx, y: cy, width: cw, height: 24)
            coordinateWatermarkCheckbox.frame = CGRect(x: cx + 2, y: cy + 28, width: cw - 4, height: 18)
        }

        moduleDocumentView.frame = CGRect(x: 0, y: 0, width: panelWidth, height: max(scrollH, y + 8))
        updateModuleCards()
    }

    private func layoutActionCard(width outerW: CGFloat,
                                  innerX: CGFloat,
                                  contentW: CGFloat,
                                  gap: CGFloat) {
        let x = innerX
        saveLocationLabel.frame = CGRect(x: x, y: 10, width: contentW, height: 14)

        let folderY: CGFloat = 28
        let folderW = (contentW - gap) / 2
        changeFolderButton.frame = CGRect(x: x, y: folderY, width: folderW, height: 24)
        resetFolderButton.frame = CGRect(x: x + folderW + gap, y: folderY, width: folderW, height: 24)

        let namingY: CGFloat = 57
        let namingLabelW: CGFloat = 48
        let namingControlGap: CGFloat = 6
        let resetNamingW = folderW
        namingLabel.frame = CGRect(x: x + 1, y: namingY + 4, width: namingLabelW, height: 16)
        resetNamingButton.frame = CGRect(x: x + folderW + gap,
                                         y: namingY,
                                         width: resetNamingW,
                                         height: 24)
        namingField.frame = CGRect(x: x + namingLabelW + namingControlGap,
                                   y: namingY,
                                   width: contentW - namingLabelW - namingControlGap - resetNamingW - gap,
                                   height: 24)

        overwriteCheckbox.frame = CGRect(x: x, y: 84, width: contentW, height: 18)
        privacyCheckbox.frame = CGRect(x: x, y: 104, width: contentW, height: 18)

        let exportY: CGFloat = 130
        let exportW = (contentW - gap) / 2
        exportButton.frame = CGRect(x: x, y: exportY, width: exportW, height: 32)
        batchButton.frame = CGRect(x: x + exportW + gap, y: exportY, width: exportW, height: 32)
    }

    private func layoutModuleCard(_ card: ModuleCardView,
                                  y: CGFloat,
                                  outerX: CGFloat,
                                  outerW: CGFloat,
                                  innerX: CGFloat,
                                  contentW: CGFloat,
                                  gap: CGFloat,
                                  expanded: Bool,
                                  contentHeight: CGFloat,
                                  contentLayout: (CGFloat, CGFloat, CGFloat) -> Void) -> CGFloat {
        let headerH: CGFloat = 46
        let cardH = headerH + (expanded ? contentHeight + 10 : 0)
        card.frame = CGRect(x: outerX, y: y, width: outerW, height: cardH)
        card.headerButton.frame = CGRect(x: 0, y: 0, width: outerW, height: headerH)

        let infoSize: CGFloat = 16
        let textX = innerX + infoSize + 7
        let toggleW: CGFloat = 38
        let toggleH: CGFloat = 22
        let toggleX = outerW - innerX - toggleW
        let textWidth = max(80, toggleX - textX - 10)

        card.infoButton.frame = CGRect(x: innerX, y: 9, width: infoSize, height: infoSize)
        card.titleLabel.frame = CGRect(x: textX, y: 7, width: textWidth, height: 17)
        card.summaryLabel.frame = CGRect(x: textX, y: 27, width: textWidth, height: 14)
        card.toggle.frame = CGRect(x: toggleX,
                                   y: (headerH - toggleH) / 2,
                                   width: toggleW,
                                   height: toggleH)
        card.contentContainer.frame = CGRect(x: 0, y: headerH, width: outerW, height: max(0, cardH - headerH))
        card.contentContainer.isHidden = !expanded

        if expanded {
            contentLayout(innerX, 4, contentW)
        }
        return y + cardH + 10
    }

    private func setupActions() {
        chooseButton.target = self
        chooseButton.action = #selector(choosePhotos)
        exportButton.target = self
        exportButton.action = #selector(exportCurrentJPG)
        batchButton.target = self
        batchButton.action = #selector(exportAllJPGs)
        cropButton.target = self
        cropButton.action = #selector(startCrop)
        rotateButton.target = self
        rotateButton.action = #selector(rotateCurrentPhoto)
        mirrorButton.target = self
        mirrorButton.action = #selector(mirrorCurrentPhoto)
        resetEditButton.target = self
        resetEditButton.action = #selector(resetCurrentEdits)
        cropConfirmButton.target = self
        cropConfirmButton.action = #selector(confirmCrop)
        cropCancelButton.target = self
        cropCancelButton.action = #selector(cancelCrop)
        changeFolderButton.target = self
        changeFolderButton.action = #selector(chooseOutputFolder)
        resetFolderButton.target = self
        resetFolderButton.action = #selector(resetOutputFolder)
        resetNamingButton.target = self
        resetNamingButton.action = #selector(resetOutputSuffix)
        gpsButton.target = self
        gpsButton.action = #selector(chooseGPSLocation)
        coordinateWatermarkCheckbox.target = self
        coordinateWatermarkCheckbox.action = #selector(coordinateOverlayToggled)
        overwriteCheckbox.target = self
        overwriteCheckbox.action = #selector(overwriteToggled)
        privacyCheckbox.target = self
        privacyCheckbox.action = #selector(privacyMetadataToggled)
        cropRatioPopup.target = self
        cropRatioPopup.action = #selector(changeCropRatio)
        themeSegment.target = self
        themeSegment.action = #selector(changeTheme)
        wmPopup.target = self
        wmPopup.action = #selector(changeWatermark)
        watermarkLibraryButton.target = self
        watermarkLibraryButton.action = #selector(openWatermarkLibrary)
        scaleSlider.target = self
        scaleSlider.action = #selector(changeScale)
        topButton.target = self
        topButton.action = #selector(moveTop)
        centerButton.target = self
        centerButton.action = #selector(moveCenter)
        bottomButton.target = self
        bottomButton.action = #selector(moveBottom)

        leftButton.tag = 0
        upButton.tag = 1
        downButton.tag = 2
        rightButton.tag = 3
        for button in [leftButton, upButton, downButton, rightButton] {
            button.target = self
            button.action = #selector(nudgeWatermark(_:))
        }
    }

    // MARK: - 主题

    private func applyTheme() {
        let t = isDarkTheme ? AppTheme.dark : AppTheme.light
        switch themeMode {
        case .system:
            NSApp.appearance = nil
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        }

        view.layer?.backgroundColor = t.window.cgColor
        sidebar.layer?.backgroundColor = t.sidebar.cgColor
        if let panel = view.subviews.first(where: { $0.identifier?.rawValue == "panel" }) {
            panel.layer?.backgroundColor = t.panel.cgColor
        }

        preview.isDarkTheme = isDarkTheme
        preview.theme = t
        watermarkLibraryWindowController?.applyTheme(darkMode: isDarkTheme)
        listTitleLabel.textColor = t.text

        for label in [wmLabel, scaleLabel, positionLabel, finePositionLabel, cropRatioLabel] {
            label.textColor = t.text
        }
        scaleValueLabel.textColor = t.secondaryText
        fileLabel.textColor = t.secondaryText
        hintLabel.textColor = t.secondaryText
        saveLocationLabel.textColor = overwriteOriginal ? .systemRed : t.secondaryText
        versionLabel.textColor = t.secondaryText
        updateModuleCards()
        if statusLabel.stringValue.isEmpty {
            statusLabel.textColor = t.secondaryText
        }

        themeSegment.selectedSegment = themeMode.segmentIndex
        tableView.reloadData()
        preview.needsDisplay = true
    }

    @objc private func changeTheme() {
        themeMode = ThemeMode(segmentIndex: themeSegment.selectedSegment)
        UserDefaults.standard.set(themeMode.rawValue, forKey: "watermarkTool.theme.mode")
        UserDefaults.standard.removeObject(forKey: "watermarkTool.theme.dark")
        applyTheme()
    }

    // MARK: - 水印资源

    static func loadImage(named name: String) -> NSImage? {
        for url in watermarkURLs(named: name) {
            if let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }

    static func watermarkURLs(named name: String) -> [URL] {
        var urls: [URL] = []
        let fm = FileManager.default

        if let url = Bundle.main.url(forResource: name, withExtension: nil) {
            urls.append(url)
        }
        if let resourceURL = Bundle.main.resourceURL {
            urls.append(resourceURL.appendingPathComponent(name))
        }
        if let executableDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            var dir = executableDir
            for _ in 0..<6 {
                dir = dir.deletingLastPathComponent()
                urls.append(dir.appendingPathComponent(name))
                urls.append(dir.appendingPathComponent("app/mac-app/assets").appendingPathComponent(name))
            }
        }

        var seen = Set<String>()
        return urls.filter { url in
            let path = url.path
            guard !seen.contains(path), fm.fileExists(atPath: path) else { return false }
            seen.insert(path)
            return true
        }
    }

    private func activeCanvasSize(for item: PhotoItem) -> CGSize {
        editModuleEnabled ? item.outputSize : item.sourceSize
    }

    private func storeActiveWatermarkLayout(for item: PhotoItem) {
        let layout = WatermarkLayout(scale: item.scale, rect: item.rect)
        if editModuleEnabled {
            item.editedWatermarkLayout = layout
        } else {
            item.sourceWatermarkLayout = layout
        }
    }

    private func restoreActiveWatermarkLayout(for item: PhotoItem) {
        let layout: WatermarkLayout
        if editModuleEnabled {
            layout = item.editedWatermarkLayout
                ?? WatermarkLayout(scale: item.scale, rect: item.rect)
            item.editedWatermarkLayout = layout
        } else {
            layout = item.sourceWatermarkLayout
        }
        item.scale = layout.scale
        item.rect = layout.rect
    }

    private func currentWatermark(for item: PhotoItem? = nil) -> NSImage? {
        guard watermarkModuleEnabled else { return nil }
        let targetID = item?.watermarkID ?? watermarkID
        guard WatermarkStore.shared.isUsable(id: targetID) else { return nil }
        return WatermarkStore.shared.contentImage(for: targetID)
    }

    private func previewWatermarkRect(for item: PhotoItem) -> CGRect {
        item.rect
    }

    private func refreshPreviewAfterModuleChange() {
        guard let item = selectedItem else { return }
        preview.appliesEdits = editModuleEnabled
        if editModuleEnabled {
            preview.rotationQuarters = item.rotationQuarters
            preview.imageMirrored = item.mirrored
            preview.appliedCropRect = item.cropRect
        } else {
            preview.rotationQuarters = 0
            preview.imageMirrored = false
            preview.appliedCropRect = nil
        }
        preview.imageSize = activeCanvasSize(for: item)
        preview.watermark = currentWatermark()
        preview.watermarkRect = previewWatermarkRect(for: item)
        updateCoordinateBadgePreview(for: item)
        preview.resetViewZoom()
        preview.needsDisplay = true
        fileLabel.stringValue = "分辨率：\(Int(preview.imageSize.width)) × \(Int(preview.imageSize.height)) px"
    }

    private func refreshWatermarkPopup() {
        wmPopup.removeAllItems()
        let store = WatermarkStore.shared
        var hasCustom = false
        for asset in store.allAssets {
            if !asset.isBuiltIn && !hasCustom {
                wmPopup.menu?.addItem(NSMenuItem.separator())
                hasCustom = true
            }
            let locked = !store.isUsable(id: asset.id)
            let title = locked ? "\(asset.name)（已锁定）" : asset.name
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.representedObject = asset.id
            item.isEnabled = !locked
            wmPopup.menu?.addItem(item)
        }
        let currentWatermarkAvailable = store.asset(id: watermarkID) != nil
            && store.isUsable(id: watermarkID)
        let selectableID = currentWatermarkAvailable
            ? watermarkID
            : wmPopup.itemArray.first(where: { $0.isEnabled })?.representedObject as? String
        if let selected = wmPopup.itemArray.first(where: { ($0.representedObject as? String) == selectableID }) {
            wmPopup.select(selected)
        } else {
            wmPopup.selectItem(at: -1)
        }
        wmPopup.isEnabled = !isBatchProcessing
        watermarkLibraryButton.isEnabled = !isBatchProcessing
    }

    @objc private func openWatermarkLibrary() {
        if let existing = watermarkLibraryWindowController {
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let controller = WatermarkLibraryWindowController(darkMode: isDarkTheme) { [weak self] in
            self?.handleWatermarkLibraryChange()
        }
        watermarkLibraryWindowController = controller
        controller.showWindow(nil)
        controller.window?.appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func handleWatermarkLibraryChange() {
        let storedID = WatermarkStore.shared.selectedID
        let selectionChanged = storedID != watermarkID
        watermarkID = storedID
        refreshWatermarkPopup()
        if selectionChanged {
            applyWatermarkSelectionToAllItems(preserveCenter: true)
        }
        showCurrentItem()
    }

    // MARK: - 照片导入与列表

    @objc private func choosePhotos() {
        let panel = NSOpenPanel()
        panel.title = "选择照片或整个文件夹"
        panel.message = "支持 JPG、JPEG、HEIC、HEIF；选择文件夹时会递归导入其中的照片。"
        panel.allowedContentTypes = [UTType.jpeg, UTType.heic, UTType.heif]
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.beginSheetModal(for: view.window!) { [weak self] response in
            guard response == .OK else { return }
            self?.importURLs(panel.urls)
        }
    }

    func importURLs(_ urls: [URL]) {
        let imageURLs = Self.expandImportURLs(urls)
        guard !imageURLs.isEmpty else {
            setStatus("没有可导入的 JPG / HEIC 照片，或所选文件夹中没有支持的文件。", .error)
            return
        }

        var firstNewIndex: Int?
        var failedCount = 0
        var rejectedNonHasselblad: [String] = []

        for url in imageURLs {
            let standardizedPath = url.standardizedFileURL.path
            if items.contains(where: { $0.url.standardizedFileURL.path == standardizedPath }) {
                continue
            }

            if !hasselbladImportUnlocked && !Self.isHasselbladPhoto(url: url) {
                rejectedNonHasselblad.append(url.lastPathComponent)
                continue
            }

            guard let dimensions = Self.readDimensions(url: url) else {
                failedCount += 1
                continue
            }

            let canvasSize = CGSize(width: dimensions.width, height: dimensions.height)
            let itemWatermarkID = Self.defaultWatermarkID(for: dimensions)
            let scale = defaultScale(for: itemWatermarkID, canvasSize: canvasSize)
            let rect = makeRect(position: .bottom,
                                width: canvasSize.width,
                                height: canvasSize.height,
                                watermarkID: itemWatermarkID,
                                scale: scale)
            let item = PhotoItem(url: url,
                                 dimensions: dimensions,
                                 thumbnail: nil,
                                 scale: scale,
                                 rect: rect,
                                 watermarkID: itemWatermarkID)
            let index = items.count
            items.append(item)
            scheduleThumbnail(for: item)
            if firstNewIndex == nil { firstNewIndex = index }
        }

        tableView.reloadData()
        viewDidLayout()

        if let target = firstNewIndex {
            selectRow(target)
        } else if selectedIndex == nil, !items.isEmpty {
            selectRow(0)
        } else {
            showCurrentItem()
        }

        updateControls()

        if !rejectedNonHasselblad.isEmpty {
            if firstNewIndex != nil {
                setStatus("已导入新照片；另有 \(rejectedNonHasselblad.count) 张非哈苏照片被拒绝。", .error)
            } else {
                setStatus("有 \(rejectedNonHasselblad.count) 张非哈苏照片被拒绝导入。", .error)
            }
            showNonHasselbladRejection(names: rejectedNonHasselblad)
        } else if items.isEmpty {
            setStatus(failedCount > 0 ? "有 \(failedCount) 张照片读取失败。" : "没有可导入的新照片。", .error)
        } else if failedCount > 0 {
            setStatus("已导入，另有 \(failedCount) 张照片读取失败。", .error)
        } else if let i = selectedIndex {
            setStatus("已导入 \(items.count) 张；当前第 \(i + 1) 张，可切换或继续添加。", .ok)
        }
    }

    private func showNonHasselbladRejection(names: [String]) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "暂不支持导入"
        let previewNames = names.prefix(5).joined(separator: "\n")
        let moreText = names.count > 5 ? "\n……另有 \(names.count - 5) 张" : ""
        alert.informativeText = "非哈苏设备拍摄，暂不支持导入。\n\n\(previewNames)\(moreText)"
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    @objc private func handleVersionClick() {
        guard !hasselbladImportUnlocked else { return }
        versionClickCount += 1
        versionClickResetWorkItem?.cancel()

        guard versionClickCount >= 5 else {
            let workItem = DispatchWorkItem { [weak self] in
                self?.versionClickCount = 0
            }
            versionClickResetWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: workItem)
            return
        }

        versionClickCount = 0
        promptImportUnlock()
    }

    private func promptImportUnlock() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "解锁其他照片导入"
        alert.informativeText = "请输入解锁密码："
        let passwordField = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        passwordField.placeholderString = "密码"
        alert.accessoryView = passwordField
        alert.addButton(withTitle: "解锁")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = passwordField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard passwordField.stringValue == "qwer1234" else {
            let errorAlert = NSAlert()
            errorAlert.alertStyle = .warning
            errorAlert.messageText = "密码错误"
            errorAlert.informativeText = "导入限制未解锁。"
            errorAlert.addButton(withTitle: "好")
            errorAlert.runModal()
            return
        }

        hasselbladImportUnlocked = true
        setStatus("已临时解锁：本次运行可导入其他照片；关闭 App 后自动恢复哈苏限制。", .ok)

        let successAlert = NSAlert()
        successAlert.alertStyle = .informational
        successAlert.messageText = "已解锁"
        successAlert.informativeText = "本次运行可导入非哈苏照片。关闭并重新打开 App 后，解锁自动失效。"
        successAlert.addButton(withTitle: "好")
        successAlert.runModal()
    }

    private func selectRow(_ index: Int) {
        guard items.indices.contains(index) else { return }
        selectedIndex = index
        tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        tableView.scrollRowToVisible(index)
        showCurrentItem()
    }

    private func updateListChrome() {
        listTitleLabel.stringValue = "照片列表（\(items.count)）"
    }

    private func installDeleteKeyMonitor() {
        deleteKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  event.window === self.view.window,
                  !self.isBatchProcessing,
                  event.keyCode == 51 || event.keyCode == 117 else {
                return event
            }

            if let textView = self.view.window?.firstResponder as? NSTextView,
               textView.isFieldEditor {
                return event
            }

            let row: Int?
            if let selectedIndex = self.selectedIndex, self.items.indices.contains(selectedIndex) {
                row = selectedIndex
            } else if self.tableView.selectedRow >= 0 {
                row = self.tableView.selectedRow
            } else {
                row = nil
            }

            guard let row else { return event }
            self.deletePhoto(at: row)
            return nil
        }
    }

    private func deletePhoto(at row: Int) {
        guard !isBatchProcessing, items.indices.contains(row) else { return }
        let removedName = items[row].displayName
        items.remove(at: row)
        hoveredRow = nil

        if items.isEmpty {
            selectedIndex = nil
            hoveredRow = nil
            tableView.reloadData()
            viewDidLayout()
            showEmptyState()
            updateControls()
            setStatus("已从列表移除“\(removedName)”，原文件未删除。", .secondary)
            return
        }

        if let current = selectedIndex {
            if row < current {
                selectedIndex = current - 1
            } else if row == current {
                selectedIndex = min(row, items.count - 1)
            }
        } else {
            selectedIndex = min(row, items.count - 1)
        }

        tableView.reloadData()
        viewDidLayout()
        if let selectedIndex {
            selectRow(selectedIndex)
        } else {
            showEmptyState()
        }
        updateControls()
        setStatus("已从列表移除“\(removedName)”，原文件未删除。", .secondary)
    }

    private func updateVisibleDeleteButtons() {
        for row in 0..<tableView.numberOfRows {
            guard let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? PhotoCellView else { continue }
            cell.setDeleteVisible(hoveredRow == row, animated: true)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("PhotoCell")
        let cell: PhotoCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? PhotoCellView {
            cell = reused
        } else {
            cell = PhotoCellView()
            cell.identifier = identifier

            let imageView = NSImageView()
            imageView.translatesAutoresizingMaskIntoConstraints = false
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.wantsLayer = true
            imageView.layer?.cornerRadius = 5
            imageView.layer?.masksToBounds = true
            cell.imageView = imageView
            cell.addSubview(imageView)

            let textField = NSTextField(labelWithString: "")
            textField.translatesAutoresizingMaskIntoConstraints = false
            textField.font = .systemFont(ofSize: 10.5)
            textField.textColor = isDarkTheme ? NSColor(white: 0.78, alpha: 1) : NSColor(red: 0.18, green: 0.22, blue: 0.28, alpha: 1)
            textField.lineBreakMode = .byTruncatingTail
            textField.maximumNumberOfLines = 2
            cell.textField = textField
            cell.addSubview(textField)

            NSLayoutConstraint.activate([
                imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                imageView.widthAnchor.constraint(equalToConstant: 42),
                imageView.heightAnchor.constraint(equalToConstant: 42),

                textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 8),
                textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -28),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
        }

        let item = items[row]
        cell.onDelete = { [weak self] in
            self?.deletePhoto(at: row)
        }
        cell.textField?.textColor = isDarkTheme ? NSColor(white: 0.82, alpha: 1) : NSColor(red: 0.18, green: 0.22, blue: 0.28, alpha: 1)
        cell.deleteButton.contentTintColor = isDarkTheme ? NSColor(white: 0.62, alpha: 1) : NSColor(white: 0.42, alpha: 1)
        if let thumbnail = thumbnailCache.object(forKey: item.url as NSURL) {
            cell.imageView?.image = thumbnail
        } else {
            cell.imageView?.image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
            cell.imageView?.contentTintColor = isDarkTheme ? NSColor(white: 0.45, alpha: 1) : NSColor(white: 0.55, alpha: 1)
            scheduleThumbnail(for: item)
        }
        cell.textField?.stringValue = "\(item.displayName)\n\(item.fileSizeText)"
        cell.setDeleteVisible(hoveredRow == row, animated: false)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard row >= 0 else { return }
        selectedIndex = row
        showCurrentItem()
    }

    private func showEmptyState() {
        selectedIndex = nil
        preview.photo = nil
        preview.imageSize = .zero
        preview.sourceImageSize = .zero
        preview.appliedCropRect = nil
        preview.isCropping = false
        preview.watermark = nil
        preview.watermarkRect = nil
        preview.coordinateBadgeImage = nil
        preview.coordinateBadgeRect = nil
        setCropUI(false)
        preview.needsDisplay = true
        fileLabel.stringValue = "分辨率：—"
        updateListChrome()
        scaleSlider.doubleValue = 100
        scaleValueLabel.stringValue = "100%"
        view.window?.title = appDisplayName
        refreshWatermarkPopup()
    }

    private func showCurrentItem() {
        guard let item = selectedItem else {
            showEmptyState()
            updateControls()
            return
        }

        let outputSize = activeCanvasSize(for: item)
        let itemID = item.id
        watermarkID = item.watermarkID
        setCropUI(false)
        preview.sourceImageSize = item.sourceSize
        preview.appliesEdits = editModuleEnabled
        if editModuleEnabled {
            preview.rotationQuarters = item.rotationQuarters
            preview.imageMirrored = item.mirrored
            preview.appliedCropRect = item.cropRect
        } else {
            preview.rotationQuarters = 0
            preview.imageMirrored = false
            preview.appliedCropRect = nil
        }
        preview.imageSize = outputSize
        preview.resetViewZoom()
        if let cached = thumbnailCache.object(forKey: item.url as NSURL) {
            preview.photo = cached.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }

        let token = UUID()
        previewLoadToken = token
        let url = item.url
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let cg = Self.loadOrientedCGImage(url: url, maxPixelSize: 1600)
            DispatchQueue.main.async {
                guard let self,
                      token == self.previewLoadToken,
                      self.selectedItem?.id == itemID else { return }
                self.preview.photo = cg
                self.preview.needsDisplay = true
            }
        }
        preview.watermark = currentWatermark()
        preview.watermarkRect = previewWatermarkRect(for: item)
        updateCoordinateBadgePreview(for: item)
        preview.needsDisplay = true

        fileLabel.stringValue = "分辨率：\(Int(outputSize.width)) × \(Int(outputSize.height)) px"
        updateListChrome()

        let baseScale = defaultScale(for: item.watermarkID, canvasSize: activeCanvasSize(for: item))
        let percent = baseScale > 0 ? Int((item.scale / baseScale * 100).rounded()) : 100
        scaleSlider.doubleValue = Double(percent)
        scaleValueLabel.stringValue = "\(percent)%"

        refreshWatermarkPopup()
        updateControls()
        view.window?.title = "\(appDisplayName) - \(item.displayName)"
    }

    private func scheduleThumbnail(for item: PhotoItem) {
        let url = item.url
        guard thumbnailCache.object(forKey: url as NSURL) == nil,
              !loadingThumbnails.contains(url) else { return }
        loadingThumbnails.insert(url)

        thumbnailQueue.async { [weak self] in
            let image = Self.loadThumbnail(url: url, maxPixelSize: 280)
            DispatchQueue.main.async {
                guard let self else { return }
                self.loadingThumbnails.remove(url)
                if let image {
                    self.thumbnailCache.setObject(image, forKey: url as NSURL)
                    if let row = self.items.firstIndex(where: { $0.url == url }) {
                        self.tableView.reloadData(forRowIndexes: IndexSet(integer: row),
                                                  columnIndexes: IndexSet(integer: 0))
                    }
                }
            }
        }
    }

    // MARK: - 图片读取

    static let supportedImportExtensions: Set<String> = ["jpg", "jpeg", "heic", "heif"]

    static func isSupportedImportURL(_ url: URL) -> Bool {
        supportedImportExtensions.contains(url.pathExtension.lowercased())
    }

    static func isJPEGURL(_ url: URL) -> Bool {
        ["jpg", "jpeg"].contains(url.pathExtension.lowercased())
    }

    static func expandImportURLs(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        var seen = Set<String>()
        let fileManager = FileManager.default

        func appendFile(_ url: URL) {
            let standardizedPath = url.standardizedFileURL.path
            guard isSupportedImportURL(url), !seen.contains(standardizedPath) else { return }
            seen.insert(standardizedPath)
            result.append(url)
        }

        for rootURL in urls {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: rootURL.path, isDirectory: &isDirectory) else {
                appendFile(rootURL)
                continue
            }

            if isDirectory.boolValue {
                guard let enumerator = fileManager.enumerator(
                    at: rootURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for case let fileURL as URL in enumerator {
                    appendFile(fileURL)
                }
            } else {
                appendFile(rootURL)
            }
        }
        return result
    }

    static func isHasselbladPhoto(url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return false
        }

        if let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any],
           let make = tiff[kCGImagePropertyTIFFMake as String] as? String,
           make.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().contains("hasselblad") {
            return true
        }

        return metadataContainsHasselblad(properties)
    }

    private static func metadataContainsHasselblad(_ value: Any) -> Bool {
        if let string = value as? String {
            return string.lowercased().contains("hasselblad")
        }
        if let dictionary = value as? [String: Any] {
            return dictionary.values.contains { metadataContainsHasselblad($0) }
        }
        if let array = value as? [Any] {
            return array.contains { metadataContainsHasselblad($0) }
        }
        return false
    }

    static func readDimensions(url: URL) -> PhotoDimensions? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        guard let rawWidth = props[kCGImagePropertyPixelWidth] as? Int,
              let rawHeight = props[kCGImagePropertyPixelHeight] as? Int else { return nil }

        let orientationRaw = props[kCGImagePropertyOrientation] as? UInt32 ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: orientationRaw) ?? .up
        let swapsDimensions = orientation == .left || orientation == .right
            || orientation == .leftMirrored || orientation == .rightMirrored

        let width = swapsDimensions ? rawHeight : rawWidth
        let height = swapsDimensions ? rawWidth : rawHeight
        return PhotoDimensions(width: width,
                               height: height,
                               orientation: height > width ? .portrait : .landscape)
    }

    static func loadThumbnail(url: URL, maxPixelSize: Int) -> NSImage? {
        guard let cg = loadOrientedCGImage(url: url, maxPixelSize: maxPixelSize) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    static func loadOrientedCGImage(url: URL, maxPixelSize: Int = 20000) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCache: false
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: - 裁切、旋转与镜像

    private func setCropControlsHidden(_ hidden: Bool) {
        cropRatioLabel.isHidden = hidden
        cropRatioPopup.isHidden = hidden
        cropConfirmButton.isHidden = hidden
        cropCancelButton.isHidden = hidden
        cropButton.isHidden = !hidden
        rotateButton.isHidden = !hidden
        mirrorButton.isHidden = !hidden
        resetEditButton.isHidden = !hidden
    }

    private func setCropUI(_ active: Bool) {
        isCroppingUI = active
        setCropControlsHidden(!active)
        if active {
            applyEditModuleState(true)
            syncModuleSwitches()
        }
        if isViewLoaded { viewDidLayout() }
        updateControls()
    }

    private func resetWatermarkLayout(for item: PhotoItem) {
        let canvasSize = activeCanvasSize(for: item)
        let itemWatermarkID = item.watermarkID
        let scale = defaultScale(for: itemWatermarkID, canvasSize: canvasSize)
        item.scale = scale
        item.rect = makeRect(position: .bottom,
                             width: canvasSize.width,
                             height: canvasSize.height,
                             watermarkID: itemWatermarkID,
                             scale: scale)
    }

    private func cropAspectRatio(for index: Int) -> CGFloat? {
        switch index {
        case 1: return 16.0 / 9.0
        case 2: return 4.0 / 3.0
        case 3: return 3.0 / 2.0
        case 4: return 1.0
        case 5: return 9.0 / 16.0
        default: return nil
        }
    }

    @objc private func startCrop() {
        guard let item = selectedItem, !isBatchProcessing else { return }
        cropRatioPopup.selectItem(at: 0)

        // 裁切框始终基于“旋转/镜像后、未裁切”的完整画面，允许重新调整已有裁切。
        preview.imageSize = item.transformedSize
        preview.sourceImageSize = item.sourceSize
        preview.rotationQuarters = item.rotationQuarters
        preview.imageMirrored = item.mirrored
        preview.appliedCropRect = nil
        preview.watermark = nil
        preview.beginCrop(aspect: nil, existing: item.cropRect)

        setCropUI(true)
        setStatus("拖动裁切框或边角调整范围；默认锁定等比例，也可选择固定比例。", .normal)
    }

    @objc private func changeCropRatio() {
        guard isCroppingUI else { return }
        preview.setCropAspect(cropAspectRatio(for: cropRatioPopup.indexOfSelectedItem))
    }

    @objc private func confirmCrop() {
        guard let item = selectedItem else { return }
        let crop = preview.confirmedCropRect?.integral ?? CGRect(origin: .zero, size: item.transformedSize)
        item.cropRect = crop
        preview.endCrop()
        setCropUI(false)
        resetWatermarkLayout(for: item)
        showCurrentItem()
        setStatus("裁切已应用，水印已按新的画面比例和尺寸重新生成。", .ok)
    }

    @objc private func cancelCrop() {
        preview.endCrop()
        setCropUI(false)
        showCurrentItem()
    }

    @objc private func rotateCurrentPhoto() {
        guard let item = selectedItem, !isBatchProcessing, !isCroppingUI else { return }
        let oldTransformedSize = item.transformedSize
        if let crop = item.cropRect {
            item.cropRect = PhotoEditGeometry.rotateRectClockwise(crop, in: oldTransformedSize).integral
        }
        // 镜像会反转旋转方向；保持“在当前所见画面上顺时针旋转”的交互语义。
        item.rotationQuarters = item.mirrored
            ? (item.rotationQuarters + 3) % 4
            : (item.rotationQuarters + 1) % 4
        resetWatermarkLayout(for: item)
        showCurrentItem()
        setStatus("照片已顺时针旋转 90°，水印保持正向。", .secondary)
    }

    @objc private func mirrorCurrentPhoto() {
        guard let item = selectedItem, !isBatchProcessing, !isCroppingUI else { return }
        if let crop = item.cropRect {
            item.cropRect = PhotoEditGeometry.mirrorRectHorizontally(crop, in: item.transformedSize).integral
        }
        item.mirrored.toggle()
        resetWatermarkLayout(for: item)
        showCurrentItem()
        setStatus("照片已水平镜像，水印未翻转且保持正向。", .secondary)
    }

    private func hasImageEdits(_ item: PhotoItem?) -> Bool {
        guard let item else { return false }
        return item.rotationQuarters != 0 || item.mirrored || item.cropRect != nil
    }

    @objc private func resetCurrentEdits() {
        guard let item = selectedItem, !isBatchProcessing, !isCroppingUI else { return }
        item.rotationQuarters = 0
        item.mirrored = false
        item.cropRect = nil
        resetWatermarkLayout(for: item)
        showCurrentItem()
        updateControls()
        setStatus("已重置旋转、镜像和裁切，水印位置已按原图恢复默认。", .secondary)
    }

    // MARK: - 水印几何

    static func defaultWatermarkID(for dimensions: PhotoDimensions) -> String {
        dimensions.width > dimensions.height
            ? horizontalAlphaWatermarkID
            : verticalAlphaWatermarkID
    }

    private func defaultScale(for id: String, canvasSize: CGSize) -> CGFloat {
        // 这里的比例按“裁掉透明边缘后的有效水印宽度 / 画布宽度”计算。
        // 横竖图当前使用同一基准；后续若要区分，可分别调整下面两个常量。
        let isPortrait = canvasSize.height >= canvasSize.width
        return isPortrait
            ? WatermarkLayoutMetrics.defaultPortraitVisibleWidthRatio
            : WatermarkLayoutMetrics.defaultLandscapeVisibleWidthRatio
    }

    private func watermarkPixelSize(for id: String) -> CGSize {
        guard let wm = WatermarkStore.shared.contentImage(for: id) else { return .zero }
        if let cg = wm.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return CGSize(width: cg.width, height: cg.height)
        }
        return wm.size
    }

    enum PositionPreset { case top, center, bottom }

    private func makeRect(position: PositionPreset,
                         width W: CGFloat,
                         height H: CGFloat,
                         watermarkID: String,
                         scale: CGFloat) -> CGRect {
        let wmSize = watermarkPixelSize(for: watermarkID)
        let w = W * scale
        let h = wmSize.width > 0 ? w * wmSize.height / wmSize.width : 0
        let x = (W - w) / 2
        var y: CGFloat

        let edgeMargin = W * WatermarkLayoutMetrics.edgeMarginRatio
        switch position {
        case .top:
            y = edgeMargin
        case .center:
            y = (H - h) / 2
        case .bottom:
            y = H - h - edgeMargin
        }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func makeRect(position: PositionPreset, for item: PhotoItem) -> CGRect {
        let canvasSize = activeCanvasSize(for: item)
        return makeRect(position: position,
                        width: canvasSize.width,
                        height: canvasSize.height,
                        watermarkID: item.watermarkID,
                        scale: item.scale)
    }

    private func applyWatermarkSelectionToAllItems(preserveCenter: Bool) {
        let selectedWatermarkID = watermarkID
        for item in items {
            item.watermarkID = selectedWatermarkID
            let canvasSize = activeCanvasSize(for: item)
            let W = canvasSize.width
            let H = canvasSize.height
            let old = item.rect
            let centerXRatio = preserveCenter && old.width > 0 ? old.midX / W : 0.5
            let centerYRatio = preserveCenter && old.width > 0 ? old.midY / H : 0.9

            let scale = defaultScale(for: selectedWatermarkID, canvasSize: canvasSize)
            let size = watermarkPixelSize(for: selectedWatermarkID)
            let w = W * scale
            let h = size.width > 0 ? w * size.height / size.width : 0

            item.scale = scale
            if preserveCenter {
                item.rect = CGRect(x: W * centerXRatio - w / 2,
                                   y: H * centerYRatio - h / 2,
                                   width: w,
                                   height: h)
            } else {
                item.rect = makeRect(position: .bottom,
                                     width: W,
                                     height: H,
                                     watermarkID: selectedWatermarkID,
                                     scale: scale)
            }
        }
    }

    @objc private func changeWatermark() {
        guard let id = wmPopup.selectedItem?.representedObject as? String,
              WatermarkStore.shared.asset(id: id) != nil,
              WatermarkStore.shared.isUsable(id: id) else {
            refreshWatermarkPopup()
            return
        }
        watermarkID = id
        WatermarkStore.shared.selectedID = id
        applyWatermarkSelectionToAllItems(preserveCenter: true)
        showCurrentItem()
    }

    @objc private func changeScale() {
        guard let item = selectedItem else { return }
        let canvasSize = activeCanvasSize(for: item)
        let W = canvasSize.width
        let oldCenter = CGPoint(x: item.rect.midX, y: item.rect.midY)
        let baseScale = defaultScale(for: item.watermarkID, canvasSize: canvasSize)
        item.scale = baseScale * CGFloat(scaleSlider.doubleValue / 100)

        let size = watermarkPixelSize(for: item.watermarkID)
        let w = W * item.scale
        let h = size.width > 0 ? w * size.height / size.width : 0
        item.rect = CGRect(x: oldCenter.x - w / 2,
                           y: oldCenter.y - h / 2,
                           width: w,
                           height: h)

        scaleValueLabel.stringValue = String(format: "%.0f%%", scaleSlider.doubleValue)
        preview.watermarkRect = item.rect
        preview.needsDisplay = true
    }

    @objc private func moveTop() { resetPosition(.top) }
    @objc private func moveCenter() { resetPosition(.center) }
    @objc private func moveBottom() { resetPosition(.bottom) }

    private func resetPosition(_ position: PositionPreset) {
        guard let item = selectedItem else { return }
        item.rect = makeRect(position: position, for: item)
        preview.watermarkRect = item.rect
        preview.needsDisplay = true
    }

    @objc private func nudgeWatermark(_ sender: NSButton) {
        guard let item = selectedItem else { return }
        let step = activeCanvasSize(for: item).width * 0.005
        switch sender.tag {
        case 0: item.rect.origin.x -= step // 左
        case 1: item.rect.origin.y -= step // 上
        case 2: item.rect.origin.y += step // 下
        case 3: item.rect.origin.x += step // 右
        default: break
        }
        preview.watermarkRect = item.rect
        preview.needsDisplay = true
    }

    private func updateControls() {
        let hasPhoto = selectedItem != nil
        let canInteract = hasPhoto && !isBatchProcessing
        let ready = canInteract && !isCroppingUI
        let watermarkEditingEnabled = ready && watermarkModuleEnabled && currentWatermark() != nil
        let editEnabled = ready && editModuleEnabled
        let hasExportOperation = watermarkModuleEnabled
            || editModuleEnabled
            || gpsModuleEnabled
            || stripPrivacyMetadata

        syncModuleSwitches()
        overwriteCheckbox.state = overwriteOriginal ? .on : .off
        privacyCheckbox.state = stripPrivacyMetadata ? .on : .off
        exportButton.isEnabled = ready && hasExportOperation
        batchButton.isEnabled = !items.isEmpty && !isBatchProcessing && !isCroppingUI && hasExportOperation
        let exportTooltip = hasExportOperation ? nil : "请至少开启水印、图片编辑、GPS 或清除隐私元数据中的一项。"
        exportButton.toolTip = exportTooltip
        batchButton.toolTip = exportTooltip
        chooseButton.isEnabled = !isBatchProcessing
        cropButton.isEnabled = editEnabled && !isCroppingUI
        rotateButton.isEnabled = editEnabled && !isCroppingUI
        mirrorButton.isEnabled = editEnabled && !isCroppingUI
        resetEditButton.isEnabled = editEnabled && !isCroppingUI && hasImageEdits(selectedItem)
        cropConfirmButton.isEnabled = isCroppingUI
        cropCancelButton.isEnabled = isCroppingUI
        cropRatioPopup.isEnabled = isCroppingUI
        overwriteCheckbox.isEnabled = !isBatchProcessing
        privacyCheckbox.isEnabled = !isBatchProcessing
        changeFolderButton.isEnabled = !isBatchProcessing && !overwriteOriginal
        resetFolderButton.isEnabled = !isBatchProcessing && !overwriteOriginal && !useSourceOutputDirectory
        namingField.isEnabled = !isBatchProcessing && !overwriteOriginal
        resetNamingButton.isEnabled = !isBatchProcessing && !overwriteOriginal
        gpsButton.isEnabled = !isBatchProcessing && gpsModuleEnabled
        wmPopup.isEnabled = watermarkEditingEnabled
        watermarkLibraryButton.isEnabled = !isBatchProcessing
        scaleSlider.isEnabled = watermarkEditingEnabled
        for button in [topButton, centerButton, bottomButton,
                       leftButton, upButton, downButton, rightButton] {
            button.isEnabled = watermarkEditingEnabled
        }
        batchButton.title = isBatchProcessing ? "正在导出全部…" : "导出全部照片"
        exportButton.title = isBatchProcessing ? "请稍候" : "导出当前照片"
        updateModuleCards()
    }

    // MARK: - 导出目录

    private func loadCustomOutputDirectory() -> URL? {
        let defaults = UserDefaults.standard
        if let bookmarkData = defaults.data(forKey: outputBookmarkKey) {
            var isStale = false
            if let url = try? URL(resolvingBookmarkData: bookmarkData,
                                  options: [.withSecurityScope],
                                  relativeTo: nil,
                                  bookmarkDataIsStale: &isStale) {
                if isStale,
                   let refreshed = try? url.bookmarkData(options: [.withSecurityScope],
                                                         includingResourceValuesForKeys: nil,
                                                         relativeTo: nil) {
                    defaults.set(refreshed, forKey: outputBookmarkKey)
                }
                return url
            }
        }
        if let path = defaults.string(forKey: outputPathKey) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    private func persistCustomOutputDirectory(_ url: URL) {
        let defaults = UserDefaults.standard
        defaults.set(url.path, forKey: outputPathKey)
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope],
                                                includingResourceValuesForKeys: nil,
                                                relativeTo: nil) {
            defaults.set(bookmark, forKey: outputBookmarkKey)
        }
    }

    private func updateOutputLocationUI() {
        if overwriteOriginal {
            saveLocationLabel.stringValue = "覆盖模式：导出时直接替换原始照片"
            saveLocationLabel.toolTip = "不会生成带命名后缀的新文件，操作不可撤销"
            saveLocationLabel.textColor = .systemRed
        } else if useSourceOutputDirectory || customOutputDirectory == nil {
            saveLocationLabel.stringValue = "保存位置：原照片所在目录"
            saveLocationLabel.toolTip = nil
            saveLocationLabel.textColor = isDarkTheme ? NSColor(white: 0.56, alpha: 1) : NSColor.secondaryLabelColor
        } else if let url = customOutputDirectory {
            saveLocationLabel.stringValue = "保存位置：\(url.path)"
            saveLocationLabel.toolTip = url.path
            saveLocationLabel.textColor = isDarkTheme ? NSColor(white: 0.56, alpha: 1) : NSColor.secondaryLabelColor
        }
        resetFolderButton.isEnabled = !isBatchProcessing && !overwriteOriginal && !useSourceOutputDirectory
        changeFolderButton.isEnabled = !isBatchProcessing && !overwriteOriginal
    }

    @objc private func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择合成照片的保存文件夹"
        panel.message = "后续单张和批量合成都会直接保存到这里。"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = customOutputDirectory
            ?? selectedItem?.url.deletingLastPathComponent()

        panel.beginSheetModal(for: view.window!) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.customOutputDirectory = url
            self.useSourceOutputDirectory = false
            UserDefaults.standard.set(false, forKey: self.outputSourceKey)
            self.persistCustomOutputDirectory(url)
            self.updateOutputLocationUI()
            self.setStatus("后续合成将保存到：\(url.path)", .ok)
        }
    }

    @objc private func resetOutputFolder() {
        useSourceOutputDirectory = true
        UserDefaults.standard.set(true, forKey: outputSourceKey)
        updateOutputLocationUI()
        updateControls()
        setStatus("已恢复为保存到每张原照片所在目录。", .secondary)
    }

    @objc private func resetOutputSuffix() {
        outputSuffix = defaultOutputSuffix
        namingField.stringValue = defaultOutputSuffix
        UserDefaults.standard.set(defaultOutputSuffix, forKey: outputSuffixKey)
        setStatus("已恢复默认命名规则：原文件名\(defaultOutputSuffix).jpg。", .secondary)
    }

    private func commitOutputSuffix() {
        let normalized = Self.sanitizedOutputSuffix(namingField.stringValue)
        outputSuffix = normalized
        if namingField.stringValue != normalized {
            namingField.stringValue = normalized
        }
        UserDefaults.standard.set(normalized, forKey: outputSuffixKey)
    }

    @objc private func overwriteToggled() {
        let wantsOverwrite = overwriteCheckbox.state == .on
        if wantsOverwrite {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "开启“覆盖原图”？"
            alert.informativeText = "开启后，导出 JPG 时会直接替换原始 JPG，不再生成带命名后缀的副本。HEIC/HEIF 原图不会被直接替换，会在同目录导出转换后的 JPG。\n\n建议先备份重要照片。"
            alert.addButton(withTitle: "取消")
            let confirm = alert.addButton(withTitle: "确认开启")
            confirm.hasDestructiveAction = true

            if alert.runModal() == .alertSecondButtonReturn {
                overwriteOriginal = true
            } else {
                overwriteOriginal = false
            }
        } else {
            overwriteOriginal = false
        }

        updateOutputLocationUI()
        updateControls()
    }

    @objc private func privacyMetadataToggled() {
        stripPrivacyMetadata = privacyCheckbox.state == .on
        UserDefaults.standard.set(stripPrivacyMetadata, forKey: stripPrivacyMetadataKey)
        setStatus(
            stripPrivacyMetadata
                ? "导出时将清除原 GPS、序列号、作者/软件信息和 XMP；手动写入的新 GPS 仍会保留。"
                : "导出时保留原始 EXIF 元数据。",
            .secondary
        )
    }

    private func confirmOverwriteAtExport(count: Int) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = count == 1 ? "确认覆盖原始照片？" : "确认覆盖 \(count) 张原始照片？"
        alert.informativeText = "JPG 原文件会被直接替换且不生成副本，通常无法撤销；HEIC/HEIF 会保留原图并在同目录导出 JPG 副本。\n\n请确认已经备份需要保留的照片。"
        alert.addButton(withTitle: "取消导出")
        let confirm = alert.addButton(withTitle: "确认覆盖")
        confirm.hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func outputDirectory(for item: PhotoItem) -> URL {
        if !useSourceOutputDirectory, let customOutputDirectory {
            return customOutputDirectory
        }
        return item.url.deletingLastPathComponent()
    }

    private func ensureWritableDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) || !isDirectory.boolValue {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return FileManager.default.isWritableFile(atPath: url.path)
    }

    private func showOutputPermissionError(_ directory: URL) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "无法写入保存目录"
        alert.informativeText = "当前目录没有写入权限：\n\(directory.path)\n\n请点击“更改目录”选择其他文件夹，或恢复为原照片目录。"
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    // MARK: - GPS 写入

    private var activeCoordinateOverlayEnabled: Bool {
        gpsModuleEnabled && coordinateOverlayEnabled && gpsLocation != nil
    }

    private func disableCoordinateOverlayForWatermark() {
        guard activeCoordinateOverlayEnabled else { return }
        coordinateOverlayEnabled = false
        UserDefaults.standard.set(false, forKey: gpsCoordinateOverlayKey)
        coordinateWatermarkCheckbox.state = .off
        if let item = selectedItem {
            updateCoordinateBadgePreview(for: item)
            preview.needsDisplay = true
        }
        setStatus("已开启图片水印，并自动关闭经纬度水印；二者不能同时添加。", .secondary)
    }

    private func handleGPSModuleEnabled() {
        if coordinateOverlayEnabled && watermarkModuleEnabled {
            if confirmReplacingWatermarkWithCoordinate() {
                watermarkModuleEnabled = false
                watermarkCardExpanded = false
                syncModuleSwitches()
                updateModuleCards()
                setStatus("已开启 GPS 模块，并保留经纬度水印；图片水印已自动关闭。", .secondary)
            } else {
                coordinateOverlayEnabled = false
                UserDefaults.standard.set(false, forKey: gpsCoordinateOverlayKey)
                coordinateWatermarkCheckbox.state = .off
                setStatus("已保留图片水印，未启用经纬度水印；GPS 位置写入仍可单独使用。", .secondary)
            }
        }

        if gpsLocation == nil {
            chooseGPSLocation()
        }
    }

    private func currentCoordinateBadgeContent() -> CoordinateBadgeContent? {
        guard gpsModuleEnabled, coordinateOverlayEnabled, let location = gpsLocation else { return nil }
        return CoordinateBadgeContent(coordinate: location.coordinateWatermarkText)
    }

    private func updateCoordinateBadgePreview(for item: PhotoItem) {
        guard let content = currentCoordinateBadgeContent() else {
            preview.coordinateBadgeImage = nil
            preview.coordinateBadgeRect = nil
            return
        }

        let size = activeCanvasSize(for: item)
        let badge = CoordinateBadgeRenderer.make(
            content: content,
            canvasWidth: size.width,
            canvasHeight: size.height
        )
        preview.coordinateBadgeImage = badge?.image
        preview.coordinateBadgeRect = badge?.rect
    }

    @objc private func coordinateOverlayToggled() {
        let wantsEnabled = coordinateWatermarkCheckbox.state == .on

        if wantsEnabled && watermarkModuleEnabled && !confirmReplacingWatermarkWithCoordinate() {
            coordinateOverlayEnabled = false
            UserDefaults.standard.set(false, forKey: gpsCoordinateOverlayKey)
            coordinateWatermarkCheckbox.state = .off
            if let item = selectedItem {
                updateCoordinateBadgePreview(for: item)
                preview.needsDisplay = true
            }
            updateGPSUI()
            return
        }

        coordinateOverlayEnabled = wantsEnabled
        UserDefaults.standard.set(coordinateOverlayEnabled, forKey: gpsCoordinateOverlayKey)

        if coordinateOverlayEnabled && watermarkModuleEnabled {
            watermarkModuleEnabled = false
            watermarkCardExpanded = false
            syncModuleSwitches()
            updateModuleCards()
            refreshPreviewAfterModuleChange()
            setStatus("已开启经纬度水印，并自动关闭图片水印；二者不能同时添加。", .secondary)
        } else {
            if let item = selectedItem {
                updateCoordinateBadgePreview(for: item)
                preview.needsDisplay = true
            }
            setStatus(coordinateOverlayEnabled ? "导出时会在照片底部添加经纬度水印。" : "已关闭经纬度水印，GPS 元数据写入不受影响。", .secondary)
        }

        updateGPSUI()
        updateControls()
        view.needsLayout = true
    }

    private func confirmReplacingCoordinateWithWatermark() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "开启图片水印？"
        alert.informativeText = "图片水印与经纬度水印不能同时添加。继续后将自动关闭“添加经纬度水印”，GPS 位置写入不受影响。"
        alert.addButton(withTitle: "开启并关闭经纬度水印")
        alert.addButton(withTitle: "取消")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func confirmReplacingWatermarkWithCoordinate() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "开启经纬度水印？"
        alert.informativeText = "经纬度水印与图片水印不能同时添加。继续后将自动关闭“添加水印”模块，GPS 位置写入不受影响。"
        alert.addButton(withTitle: "开启并关闭图片水印")
        alert.addButton(withTitle: "取消")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func updateGPSUI() {
        gpsButton.image = NSImage(
            systemSymbolName: gpsLocation == nil ? "mappin.and.ellipse" : "mappin.circle.fill",
            accessibilityDescription: "位置"
        )
        gpsButton.imagePosition = .imageLeading
        if let location = gpsLocation {
            gpsButton.title = location.displayText
            gpsButton.toolTip = location.displayText
        } else {
            gpsButton.title = "搜索或输入坐标"
            gpsButton.toolTip = "选择地点或手动输入 WGS-84 经纬度"
        }
        coordinateWatermarkCheckbox.state = coordinateOverlayEnabled ? .on : .off
        coordinateWatermarkCheckbox.isEnabled = gpsLocation != nil
        coordinateWatermarkCheckbox.toolTip = "经纬度水印与图片水印互斥；开启前会询问，并自动关闭另一个水印模块。"
        hintLabel.stringValue = Self.baseUsageHint
        updateModuleCards()
        view.needsLayout = true
    }

    private func persistGPSLocation() {
        guard let location = gpsLocation else { return }
        let d = UserDefaults.standard
        d.set(location.latitude, forKey: gpsLatitudeKey)
        d.set(location.longitude, forKey: gpsLongitudeKey)
        d.set(location.name, forKey: gpsNameKey)
    }

    @objc private func chooseGPSLocation() {
        let appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)
        let picker = LocationPickerViewController(initialLocation: gpsLocation, darkMode: isDarkTheme)
        let popover = NSPopover()
        popover.contentViewController = picker
        popover.appearance = appearance
        popover.behavior = .transient
        popover.animates = true

        picker.onPick = { [weak self, weak popover] location in
            guard let self else { return }
            self.gpsLocation = location
            self.gpsModuleEnabled = true
            self.gpsCardExpanded = true
            self.persistGPSLocation()
            self.updateGPSUI()
            self.updateControls()
            if let item = self.selectedItem {
                self.updateCoordinateBadgePreview(for: item)
                self.preview.needsDisplay = true
            }
            self.setStatus("导出时将写入位置：\(location.displayText)", .secondary)
            popover?.close()
        }

        popover.show(relativeTo: gpsButton.bounds, of: gpsButton, preferredEdge: .maxY)
    }

    private func validatedGPSForExport() -> GPSLocation? {
        guard gpsModuleEnabled else { return nil }
        if let location = gpsLocation { return location }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "尚未设置 GPS 坐标"
        alert.informativeText = "请在“写入 GPS 位置”模块中选择坐标，或关闭该模块后再导出。"
        alert.addButton(withTitle: "好")
        alert.runModal()
        return nil
    }

    // MARK: - 单张导出

    @objc private func exportCurrentJPG() {
        guard let item = selectedItem else {
            setStatus("请先导入照片。", .error)
            return
        }

        let gpsCoordinate: GPSLocation?
        if gpsModuleEnabled {
            guard let location = validatedGPSForExport() else { return }
            gpsCoordinate = location
        } else {
            gpsCoordinate = nil
        }

        if overwriteOriginal && !confirmOverwriteAtExport(count: 1) {
            setStatus("已取消导出，原始照片未修改。", .secondary)
            return
        }

        let sourceIsJPEG = Self.isJPEGURL(item.url)
        let directlyOverwriteSource = overwriteOriginal && sourceIsJPEG
        let directory = directlyOverwriteSource
            ? item.url.deletingLastPathComponent()
            : outputDirectory(for: item)
        let didStartAccessing = directory.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                directory.stopAccessingSecurityScopedResource()
            }
        }

        guard ensureWritableDirectory(directory) else {
            showOutputPermissionError(directory)
            setStatus("保存失败：目录没有写入权限。", .error)
            return
        }

        commitOutputSuffix()
        let coordinateOverlay = gpsModuleEnabled && coordinateOverlayEnabled
            ? gpsCoordinate.map { CoordinateBadgeContent(coordinate: $0.coordinateWatermarkText) }
            : nil

        let data: Data
        do {
            data = try Self.renderJPEG(item: item,
                                       watermarkID: item.watermarkID,
                                       gps: gpsCoordinate,
                                       coordinateOverlay: coordinateOverlay,
                                       includeWatermark: watermarkModuleEnabled,
                                       applyEdits: editModuleEnabled,
                                       stripPrivateMetadata: stripPrivacyMetadata)
        } catch {
            setStatus("导出失败：\(error.localizedDescription)", .error)
            return
        }

        let outputURL = directlyOverwriteSource
            ? item.url
            : Self.uniqueOutputURL(for: item.url, in: directory, suffix: outputSuffix)
        do {
            try data.write(to: outputURL, options: .atomic)
            if directlyOverwriteSource {
                setStatus("已覆盖原图：\(outputURL.path)", .ok)
            } else if overwriteOriginal && !sourceIsJPEG {
                setStatus("HEIC/HEIF 未直接覆盖，已导出 JPG：\(outputURL.path)", .ok)
            } else {
                setStatus("已保存到：\(outputURL.path)", .ok)
            }
            askToRevealExportedFile(outputURL)
        } catch {
            showOutputPermissionError(directory)
            setStatus("保存失败：\(error.localizedDescription)", .error)
        }
    }

    // MARK: - 批量导出

    @objc private func exportAllJPGs() {
        guard !items.isEmpty else {
            setStatus("请先添加照片。", .error)
            return
        }

        let fixedFolder: URL?
        if overwriteOriginal {
            fixedFolder = nil
        } else {
            fixedFolder = useSourceOutputDirectory ? nil : customOutputDirectory
            if fixedFolder == nil && !useSourceOutputDirectory {
                setStatus("自定义保存目录不可用，请重新选择目录或恢复默认。", .error)
                return
            }
        }

        let gpsCoordinate: GPSLocation?
        if gpsModuleEnabled {
            guard let location = validatedGPSForExport() else { return }
            gpsCoordinate = location
        } else {
            gpsCoordinate = nil
        }

        if overwriteOriginal && !confirmOverwriteAtExport(count: items.count) {
            setStatus("已取消批量导出，原始照片未修改。", .secondary)
            return
        }

        commitOutputSuffix()
        let coordinateOverlay = gpsModuleEnabled && coordinateOverlayEnabled
            ? gpsCoordinate.map { CoordinateBadgeContent(coordinate: $0.coordinateWatermarkText) }
            : nil

        runBatchExport(to: fixedFolder,
                       gps: gpsCoordinate,
                       coordinateOverlay: coordinateOverlay,
                       suffix: outputSuffix,
                       overwrite: overwriteOriginal,
                       includeWatermark: watermarkModuleEnabled,
                       applyEdits: editModuleEnabled,
                       stripPrivateMetadata: stripPrivacyMetadata)
    }

    private func runBatchExport(to fixedFolder: URL?,
                                gps: GPSLocation?,
                                coordinateOverlay: CoordinateBadgeContent?,
                                suffix: String,
                                overwrite: Bool,
                                includeWatermark: Bool,
                                applyEdits: Bool,
                                stripPrivateMetadata: Bool) {
        let snapshot = items
        let exportSuffix = Self.sanitizedOutputSuffix(suffix)
        isBatchProcessing = true
        updateControls()
        setStatus("开始导出 \(snapshot.count) 张照片…", .processing)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var successCount = 0
            var failures: [String] = []
            var exportedURLs: [URL] = []
            let didStartFolderAccess = fixedFolder?.startAccessingSecurityScopedResource() ?? false
            defer {
                if didStartFolderAccess, let folder = fixedFolder {
                    folder.stopAccessingSecurityScopedResource()
                }
            }

            if let folder = fixedFolder {
                let isWritable = self?.ensureWritableDirectory(folder) ?? false
                if !isWritable {
                    DispatchQueue.main.async {
                    self?.isBatchProcessing = false
                    self?.updateControls()
                    self?.showOutputPermissionError(folder)
                    self?.setStatus("保存目录没有写入权限。", .error)
                }
                return
                }
            }

            for (index, item) in snapshot.enumerated() {
                autoreleasepool {
                    do {
                        let directlyOverwriteSource = overwrite && Self.isJPEGURL(item.url)
                        let directory = fixedFolder ?? item.url.deletingLastPathComponent()
                        if fixedFolder == nil,
                           !FileManager.default.isWritableFile(atPath: directory.path) {
                            throw NSError(domain: "WatermarkTool",
                                          code: 1,
                                          userInfo: [NSLocalizedDescriptionKey: "原照片目录没有写入权限"])
                        }
                        let data = try Self.renderJPEG(item: item,
                                                       watermarkID: item.watermarkID,
                                                       gps: gps,
                                                       coordinateOverlay: coordinateOverlay,
                                                       includeWatermark: includeWatermark,
                                                       applyEdits: applyEdits,
                                                       stripPrivateMetadata: stripPrivateMetadata)
                        let outputURL = directlyOverwriteSource
                            ? item.url
                            : Self.uniqueOutputURL(for: item.url, in: directory, suffix: exportSuffix)
                        try data.write(to: outputURL, options: .atomic)
                        successCount += 1
                        exportedURLs.append(outputURL)
                        DispatchQueue.main.async {
                            self?.setStatus("正在导出 \(index + 1)/\(snapshot.count)：\(item.displayName)", .processing)
                        }
                    } catch {
                        failures.append("\(item.displayName)：\(error.localizedDescription)")
                    }
                }
            }

            DispatchQueue.main.async {
                self?.finishBatchExport(
                    success: successCount,
                    failures: failures,
                    exportedURLs: exportedURLs,
                    locationDescription: overwrite
                        ? "已直接覆盖原始照片"
                        : (fixedFolder?.path ?? "各照片原所在目录")
                )
            }
        }
    }

    private func finishBatchExport(success: Int,
                                   failures: [String],
                                   exportedURLs: [URL],
                                   locationDescription: String) {
        isBatchProcessing = false
        updateControls()

        if failures.isEmpty {
            setStatus("全部完成：成功导出 \(success) 张。", .ok)
        } else {
            setStatus("完成 \(success) 张，失败 \(failures.count) 张。", .error)
        }

        let alert = NSAlert()
        alert.alertStyle = failures.isEmpty ? .informational : .warning
        alert.messageText = failures.isEmpty ? "全部导出完成" : "批量导出完成，部分失败"
        var text = "成功 \(success) 张。\n保存位置：\(locationDescription)"
        if !failures.isEmpty {
            text += "\n\n失败 \(failures.count) 张：\n" + failures.prefix(5).joined(separator: "\n")
            if failures.count > 5 { text += "\n…" }
        }
        alert.informativeText = text

        let revealButtonReturn: NSApplication.ModalResponse = .alertFirstButtonReturn
        if exportedURLs.isEmpty {
            alert.addButton(withTitle: "好")
            alert.runModal()
        } else {
            alert.addButton(withTitle: "在 Finder 中显示")
            alert.addButton(withTitle: "不打开")
            if alert.runModal() == revealButtonReturn {
                revealExportedFiles(Array(exportedURLs.prefix(1)))
            }
        }
    }

    private func askToRevealExportedFile(_ url: URL) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "导出完成"
        alert.informativeText = "是否在 Finder 中定位刚导出的照片？\n\(url.path)"
        alert.addButton(withTitle: "在 Finder 中显示")
        alert.addButton(withTitle: "不打开")
        if alert.runModal() == .alertFirstButtonReturn {
            revealExportedFiles([url])
        }
    }

    private func revealExportedFiles(_ urls: [URL]) {
        let uniqueURLs = Array(NSOrderedSet(array: urls.map { $0.standardizedFileURL })) as? [URL] ?? urls
        NSWorkspace.shared.activateFileViewerSelecting(uniqueURLs)
    }

    static func sanitizedOutputSuffix(_ raw: String) -> String {
        var normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.lowercased().hasSuffix(".jpeg") {
            normalized = String(normalized.dropLast(5))
        } else if normalized.lowercased().hasSuffix(".jpg") {
            normalized = String(normalized.dropLast(4))
        }
        normalized = normalized
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty { normalized = "_2027" }
        if normalized.count > 80 { normalized = String(normalized.prefix(80)) }
        return normalized
    }

    private static func uniqueOutputURL(for sourceURL: URL, in folder: URL, suffix rawSuffix: String) -> URL {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let suffix = sanitizedOutputSuffix(rawSuffix)
        let first = folder.appendingPathComponent("\(baseName)\(suffix).jpg")
        if !FileManager.default.fileExists(atPath: first.path) { return first }

        var index = 1
        while true {
            let candidate = folder.appendingPathComponent("\(baseName)\(suffix)-\(index).jpg")
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }

    // MARK: - JPEG 渲染

    enum RenderError: LocalizedError {
        case photoReadFailed
        case watermarkMissing
        case watermarkLocked
        case bitmapContextFailed
        case jpegEncodingFailed

        var errorDescription: String? {
            switch self {
            case .photoReadFailed: return "原图读取失败"
            case .watermarkMissing: return "水印素材缺失"
            case .watermarkLocked: return "该水印尚未解锁"
            case .bitmapContextFailed: return "创建绘图上下文失败"
            case .jpegEncodingFailed: return "JPEG 编码失败"
            }
        }
    }

    private static func gpsImageProperties(for location: GPSLocation) -> [String: Any] {
        var gps: [String: Any] = [:]
        gps[kCGImagePropertyGPSLatitude as String] = abs(location.latitude)
        gps[kCGImagePropertyGPSLatitudeRef as String] = location.latitude >= 0 ? "N" : "S"
        gps[kCGImagePropertyGPSLongitude as String] = abs(location.longitude)
        gps[kCGImagePropertyGPSLongitudeRef as String] = location.longitude >= 0 ? "E" : "W"
        gps[kCGImagePropertyGPSMapDatum as String] = "WGS-84"
        gps[kCGImagePropertyGPSProcessingMethod as String] = "USER"
        return gps
    }

    private static func removingPrivateMetadata(from properties: [String: Any]) -> [String: Any] {
        var result = properties

        // 位置、IPTC 和 MakerNote 可能包含定位、作者、设备序列号或编辑历史。
        // ImageIO 的导出属性本身不携带独立 XMP 字典，重新编码时不会主动保留 XMP 数据包。
        result.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        result.removeValue(forKey: kCGImagePropertyMakerAppleDictionary as String)
        result.removeValue(forKey: kCGImagePropertyExifMakerNote as String)

        if var tiff = result[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            for key in [
                kCGImagePropertyTIFFSoftware as String,
                kCGImagePropertyTIFFHostComputer as String,
                kCGImagePropertyTIFFArtist as String,
            ] {
                tiff.removeValue(forKey: key)
            }
            result[kCGImagePropertyTIFFDictionary as String] = tiff
        }

        if var exif = result[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            for key in [
                kCGImagePropertyExifMakerNote as String,
                kCGImagePropertyExifBodySerialNumber as String,
                kCGImagePropertyExifLensSerialNumber as String,
                kCGImagePropertyExifCameraOwnerName as String,
                kCGImagePropertyExifUserComment as String,
                kCGImagePropertyExifImageUniqueID as String,
            ] {
                exif.removeValue(forKey: key)
            }
            result[kCGImagePropertyExifDictionary as String] = exif
        }

        if var iptc = result[kCGImagePropertyIPTCDictionary as String] as? [String: Any] {
            let privateIPTCKeys = [
                kCGImagePropertyIPTCByline as String,
                kCGImagePropertyIPTCBylineTitle as String,
                kCGImagePropertyIPTCContactInfoCity as String,
                kCGImagePropertyIPTCContactInfoCountry as String,
                kCGImagePropertyIPTCContactInfoAddress as String,
                kCGImagePropertyIPTCContactInfoEmails as String,
                kCGImagePropertyIPTCContactInfoPhones as String,
                kCGImagePropertyIPTCContactInfoPostalCode as String,
                kCGImagePropertyIPTCContactInfoStateProvince as String,
                kCGImagePropertyIPTCContactInfoWebURLs as String,
                kCGImagePropertyIPTCSubLocation as String,
                kCGImagePropertyIPTCCity as String,
                kCGImagePropertyIPTCProvinceState as String,
                kCGImagePropertyIPTCCountryPrimaryLocationName as String,
            ]
            for key in privateIPTCKeys {
                iptc.removeValue(forKey: key)
            }
            result[kCGImagePropertyIPTCDictionary as String] = iptc
        }

        return result
    }

    private static func exportImageProperties(for url: URL,
                                              width: Int,
                                              height: Int,
                                              gps: GPSLocation?,
                                              stripPrivateMetadata: Bool) -> [String: Any] {
        let sourceProperties: [String: Any] = {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
                return [:]
            }
            return properties
        }()

        var result = stripPrivateMetadata
            ? removingPrivateMetadata(from: sourceProperties)
            : sourceProperties

        // 输出像素已经应用过 EXIF 方向变换，因此不能再保留原来的 Orientation，否则会二次旋转。
        result[kCGImagePropertyOrientation as String] = 1
        result[kCGImagePropertyPixelWidth as String] = width
        result[kCGImagePropertyPixelHeight as String] = height

        if var exif = result[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif["Orientation"] = 1
            result[kCGImagePropertyExifDictionary as String] = exif
        }
        if var tiff = result[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff["Orientation"] = 1
            result[kCGImagePropertyTIFFDictionary as String] = tiff
        }

        if let gps {
            // 用户本次显式选择并写入的新坐标优先；即使开启隐私清理也保留。
            result[kCGImagePropertyGPSDictionary as String] = gpsImageProperties(for: gps)
        } else if stripPrivateMetadata {
            result.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        }
        return result
    }

    private static func renderJPEG(item: PhotoItem,
                                  watermarkID: String,
                                  gps: GPSLocation? = nil,
                                  coordinateOverlay: CoordinateBadgeContent? = nil,
                                  includeWatermark: Bool = true,
                                  applyEdits: Bool = true,
                                  stripPrivateMetadata: Bool = false) throws -> Data {
        guard let cg = loadOrientedCGImage(url: item.url) else { throw RenderError.photoReadFailed }

        let editedSize = item.outputSize
        let outputSize = applyEdits ? editedSize : item.sourceSize
        let W = max(1, Int(outputSize.width.rounded()))
        let H = max(1, Int(outputSize.height.rounded()))

        var watermarkImage: CGImage?
        var exportWatermarkRect = CGRect.zero
        if includeWatermark {
            guard WatermarkStore.shared.isUsable(id: watermarkID) else {
                throw RenderError.watermarkLocked
            }
            guard let wmNSImage = WatermarkStore.shared.contentImage(for: watermarkID),
                  let wmCG = wmNSImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw RenderError.watermarkMissing
            }
            watermarkImage = wmCG

            // 调用方会在编辑模块开关时切换 PhotoItem 中对应的水印布局；
            // 因此无论是否应用编辑，item.rect 都对应当前 outputSize 坐标系。
            let layoutRect = item.rect

            let scaleX = CGFloat(W) / outputSize.width
            let scaleY = CGFloat(H) / outputSize.height
            let rect = layoutRect.applying(CGAffineTransform(scaleX: scaleX, y: scaleY))
            exportWatermarkRect = CGRect(
                x: rect.minX,
                y: CGFloat(H) - rect.minY - rect.height,
                width: rect.width,
                height: rect.height
            )
        }

        // Quartz 的 JPG 绘图上下文使用 4 字节/像素；编码交给 ImageIO 流式完成，避免额外的位图编码缓存。
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let cgContext = CGContext(
            data: nil,
            width: W,
            height: H,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw RenderError.bitmapContextFailed }

        // 照片的旋转/镜像/裁切只作用于底图；水印在变换恢复后按输出坐标正向绘制。
        cgContext.saveGState()
        cgContext.clip(to: CGRect(x: 0, y: 0, width: W, height: H))
        if applyEdits {
            PhotoEditGeometry.drawTransformedSource(
                cg,
                sourceSize: item.sourceSize,
                crop: item.cropRect,
                rotationQuarters: item.rotationQuarters,
                mirrored: item.mirrored,
                in: cgContext
            )
        } else {
            cgContext.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        }
        cgContext.restoreGState()

        if let watermarkImage {
            cgContext.draw(watermarkImage, in: exportWatermarkRect)
        }

        if let coordinateOverlay,
           let badge = CoordinateBadgeRenderer.make(
            content: coordinateOverlay,
            canvasWidth: CGFloat(W),
            canvasHeight: CGFloat(H)
           ) {
            let drawRect = CGRect(
                x: badge.rect.minX,
                y: CGFloat(H) - badge.rect.maxY,
                width: badge.rect.width,
                height: badge.rect.height
            )
            cgContext.draw(badge.image, in: drawRect)
        }

        guard let renderedImage = cgContext.makeImage() else {
            throw RenderError.jpegEncodingFailed
        }

        let outputData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            outputData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else { throw RenderError.jpegEncodingFailed }

        var encodeOptions = exportImageProperties(
            for: item.url,
            width: W,
            height: H,
            gps: gps,
            stripPrivateMetadata: stripPrivateMetadata
        )
        encodeOptions[kCGImageDestinationLossyCompressionQuality as String] = 0.95
        CGImageDestinationAddImage(destination, renderedImage, encodeOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw RenderError.jpegEncodingFailed
        }
        return outputData as Data
    }

    private enum StatusTone { case normal, processing, ok, error, secondary }

    private func setStatus(_ text: String, _ tone: StatusTone) {
        statusLabel.stringValue = text
        switch tone {
        case .normal: statusLabel.textColor = isDarkTheme ? NSColor(white: 0.72, alpha: 1) : AppTheme.light.text
        case .processing, .error:
            statusLabel.textColor = isDarkTheme
                ? NSColor(calibratedRed: 1.0, green: 0.43, blue: 0.43, alpha: 1)
                : NSColor(calibratedRed: 0.82, green: 0.16, blue: 0.16, alpha: 1)
        case .secondary: statusLabel.textColor = AppTheme.light.secondaryText
        case .ok: statusLabel.textColor = isDarkTheme
            ? NSColor(calibratedRed: 0.30, green: 0.82, blue: 0.60, alpha: 1)
            : NSColor(calibratedRed: 0.12, green: 0.52, blue: 0.32, alpha: 1)
        }
        viewDidLayout()
    }
}

extension MainViewController: NSTextFieldDelegate {
    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === namingField else { return }
        commitOutputSuffix()
    }
}

// MARK: - 水印库

final class WatermarkHoverImageView: NSImageView {
    var hoverChanged: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        trackingAreas.forEach { removeTrackingArea($0) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        hoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hoverChanged?(false)
    }
}

final class WatermarkLibraryWindowController: NSWindowController {
    private let libraryViewController: WatermarkLibraryViewController

    init(darkMode: Bool, onChange: @escaping () -> Void) {
        libraryViewController = WatermarkLibraryViewController(darkMode: darkMode, onChange: onChange)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 500),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "水印库"
        window.minSize = NSSize(width: 560, height: 420)
        window.appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        window.center()
        window.contentViewController = libraryViewController
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyTheme(darkMode: Bool) {
        window?.appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        libraryViewController.applyTheme(darkMode: darkMode)
    }
}

final class WatermarkLibraryViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private static let checkerboardColor: NSColor = {
        let tile = 12
        let image = NSImage(size: NSSize(width: tile, height: tile))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: tile, height: tile).fill()
        NSColor(calibratedWhite: 0.88, alpha: 1).setFill()
        let half = tile / 2
        NSRect(x: 0, y: 0, width: half, height: half).fill()
        NSRect(x: half, y: half, width: half, height: half).fill()
        image.unlockFocus()
        return NSColor(patternImage: image)
    }()

    private let store = WatermarkStore.shared
    private var isDarkMode: Bool
    private let onChange: () -> Void
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let uploadButton = NSButton(title: "上传水印", target: nil, action: nil)
    private let hintLabel = NSTextField(labelWithString: "支持 PNG / JPG / TIFF；PNG 透明底效果最佳。自定义水印仅保存在本机。")
    private let previewPopover = NSPopover()
    private let previewContainer = NSView()
    private let previewImageView = NSImageView()

    init(darkMode: Bool, onChange: @escaping () -> Void) {
        self.isDarkMode = darkMode
        self.onChange = onChange
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 620, height: 460))
        view.wantsLayer = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        previewContainer.wantsLayer = true
        applyTheme(darkMode: isDarkMode)

        previewImageView.imageScaling = .scaleProportionallyUpOrDown
        previewImageView.imageAlignment = .alignCenter
        previewContainer.addSubview(previewImageView)
        previewPopover.contentViewController = NSViewController()
        previewPopover.contentViewController?.view = previewContainer
        previewPopover.behavior = .applicationDefined
        previewPopover.animates = true

        hintLabel.font = .systemFont(ofSize: 11.5)
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.lineBreakMode = .byTruncatingTail
        view.addSubview(hintLabel)

        uploadButton.bezelStyle = .rounded
        uploadButton.controlSize = .regular
        uploadButton.font = .systemFont(ofSize: 12, weight: .medium)
        uploadButton.target = self
        uploadButton.action = #selector(uploadWatermarks)
        view.addSubview(uploadButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder
        view.addSubview(scrollView)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("WatermarkColumn"))
        column.width = 560
        tableView.addTableColumn(column)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.headerView = nil
        tableView.rowHeight = 76
        tableView.intercellSpacing = NSSize(width: 0, height: 8)
        tableView.backgroundColor = .clear
        tableView.allowsMultipleSelection = false
        tableView.doubleAction = #selector(useSelectedRow)
        tableView.target = self
        scrollView.documentView = tableView
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let width = view.bounds.width
        let height = view.bounds.height
        uploadButton.frame = NSRect(x: width - 136, y: height - 44, width: 116, height: 32)
        hintLabel.frame = NSRect(x: 20, y: height - 38, width: width - 170, height: 20)
        scrollView.frame = NSRect(x: 16, y: 16, width: width - 32, height: height - 72)
        tableView.tableColumns.first?.width = max(420, scrollView.contentSize.width - 4)
        for row in 0..<tableView.numberOfRows {
            if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) {
                positionRowContent(cell)
            }
        }
    }

    func applyTheme(darkMode: Bool) {
        isDarkMode = darkMode
        let appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        view.appearance = appearance
        previewPopover.appearance = appearance
        view.layer?.backgroundColor = (darkMode
            ? NSColor(red: 0.115, green: 0.125, blue: 0.145, alpha: 1)
            : NSColor(red: 0.965, green: 0.972, blue: 0.985, alpha: 1)).cgColor
        previewContainer.layer?.backgroundColor = (darkMode
            ? NSColor(red: 0.115, green: 0.125, blue: 0.145, alpha: 1)
            : NSColor.white).cgColor
        tableView.reloadData()
    }

    private func displayImage(for id: String, grayscaleWhenLocked: Bool = true) -> NSImage? {
        guard let image = store.contentImage(for: id), image.size.width > 1, image.size.height > 1 else {
            return nil
        }
        guard grayscaleWhenLocked, !store.isUsable(id: id) else { return image }
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return image
        }
        let grayscale = CIImage(cgImage: cgImage)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        guard let grayCG = CIContext(options: [.useSoftwareRenderer: false])
            .createCGImage(grayscale, from: grayscale.extent) else {
            return image
        }
        return NSImage(cgImage: grayCG, size: image.size)
    }

    private func showPreview(for id: String, anchor: NSView) {
        guard let image = displayImage(for: id, grayscaleWhenLocked: false) else { return }
        previewImageView.contentTintColor = nil
        previewImageView.alphaValue = 1
        let maxWidth: CGFloat = 340
        let maxHeight: CGFloat = 220
        let padding: CGFloat = 18
        let scale = min(maxWidth / image.size.width, maxHeight / image.size.height, 2.0)
        let imageSize = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let containerSize = NSSize(width: imageSize.width + padding * 2,
                                   height: imageSize.height + padding * 2)
        previewImageView.image = image
        previewImageView.frame = NSRect(x: padding, y: padding, width: imageSize.width, height: imageSize.height)
        previewContainer.frame = NSRect(origin: .zero, size: containerSize)
        previewPopover.contentSize = containerSize
        previewPopover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxX)
    }

    private func hidePreview() {
        previewPopover.close()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.allAssets.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let assets = store.allAssets
        guard assets.indices.contains(row) else { return nil }
        let asset = assets[row]
        let identifier = NSUserInterfaceItemIdentifier("WatermarkRowCell")
        let cell = NSTableCellView()
        cell.identifier = identifier

        let locked = !store.isUsable(id: asset.id)
        let thumb = WatermarkHoverImageView()
        thumb.tag = 1001
        thumb.image = displayImage(for: asset.id)
        thumb.contentTintColor = nil
        thumb.alphaValue = locked ? 0.68 : 1
        thumb.imageScaling = .scaleProportionallyUpOrDown
        thumb.imageAlignment = .alignCenter
        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 8
        thumb.layer?.borderWidth = 1
        thumb.layer?.borderColor = NSColor.separatorColor.cgColor
        thumb.layer?.backgroundColor = Self.checkerboardColor.cgColor
        thumb.hoverChanged = { [weak self, weak thumb] hovering in
            guard let self, let thumb else { return }
            if hovering {
                self.showPreview(for: asset.id, anchor: thumb)
            } else {
                self.hidePreview()
            }
        }
        cell.addSubview(thumb)

        let isSelected = !locked && store.selectedID == asset.id
        let selectedPrefix = isSelected ? "✓ " : ""
        let nameLabel = NSTextField(labelWithString: selectedPrefix + asset.name)
        nameLabel.tag = 1002
        nameLabel.font = .systemFont(ofSize: 13, weight: isSelected ? .semibold : .regular)
        nameLabel.textColor = locked ? .secondaryLabelColor : (isSelected ? .controlAccentColor : .labelColor)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        cell.addSubview(nameLabel)

        let typeText: String
        if asset.id == hnyWatermarkID {
            typeText = locked ? "独家水印 · 未解锁" : "独家水印 · 已解锁"
        } else if asset.isBuiltIn {
            typeText = "内置水印"
        } else {
            typeText = "自定义水印"
        }
        let typeLabel = NSTextField(labelWithString: typeText)
        typeLabel.tag = 1003
        typeLabel.font = .systemFont(ofSize: 10.5)
        typeLabel.textColor = .tertiaryLabelColor
        cell.addSubview(typeLabel)

        let useButton = NSButton(title: "使用", target: self, action: #selector(useButtonClicked(_:)))
        useButton.identifier = NSUserInterfaceItemIdentifier("watermark-row-use")
        useButton.bezelStyle = .rounded
        useButton.controlSize = .small
        useButton.isEnabled = !locked
        cell.addSubview(useButton)

        if locked {
            let unlockButton = NSButton(title: "解锁", target: self, action: #selector(unlockButtonClicked(_:)))
            unlockButton.identifier = NSUserInterfaceItemIdentifier("watermark-row-unlock")
            unlockButton.bezelStyle = .rounded
            unlockButton.controlSize = .small
            cell.addSubview(unlockButton)
        } else if asset.isBuiltIn && store.canRemove(id: asset.id) {
            let deleteButton = NSButton(title: "删除", target: self, action: #selector(deleteButtonClicked(_:)))
            deleteButton.identifier = NSUserInterfaceItemIdentifier("watermark-row-delete")
            deleteButton.bezelStyle = .rounded
            deleteButton.controlSize = .small
            deleteButton.contentTintColor = .systemRed
            deleteButton.cell?.representedObject = asset.id
            cell.addSubview(deleteButton)
        } else if asset.isBuiltIn {
            let builtInLabel = NSTextField(labelWithString: "不可编辑")
            builtInLabel.tag = 1007
            builtInLabel.font = .systemFont(ofSize: 11)
            builtInLabel.textColor = .tertiaryLabelColor
            builtInLabel.alignment = .right
            cell.addSubview(builtInLabel)
        } else {
            let renameButton = NSButton(title: "重命名", target: self, action: #selector(renameButtonClicked(_:)))
            renameButton.identifier = NSUserInterfaceItemIdentifier("watermark-row-rename")
            renameButton.bezelStyle = .rounded
            renameButton.controlSize = .small
            cell.addSubview(renameButton)

            let deleteButton = NSButton(title: "删除", target: self, action: #selector(deleteButtonClicked(_:)))
            deleteButton.identifier = NSUserInterfaceItemIdentifier("watermark-row-delete")
            deleteButton.bezelStyle = .rounded
            deleteButton.controlSize = .small
            deleteButton.contentTintColor = .systemRed
            deleteButton.cell?.representedObject = asset.id
            cell.addSubview(deleteButton)
        }

        positionRowContent(cell)
        (rowControl(cell, id: "watermark-row-use") as? NSButton)?.tag = row
        (rowControl(cell, id: "watermark-row-unlock") as? NSButton)?.tag = row
        (rowControl(cell, id: "watermark-row-rename") as? NSButton)?.tag = row
        (rowControl(cell, id: "watermark-row-delete") as? NSButton)?.tag = row
        return cell
    }

    private func rowControl(_ cell: NSView, id: String) -> NSView? {
        cell.subviews.first { $0.identifier?.rawValue == id }
    }

    private func positionRowContent(_ cell: NSView) {
        enum Layout {
            static let trailingMargin: CGFloat = 12
            static let thumbnailX: CGFloat = 12
            static let thumbnailSize: CGFloat = 56
            static let textX: CGFloat = 82
            static let textTrailingGap: CGFloat = 12
            static let buttonY: CGFloat = 25
            static let buttonHeight: CGFloat = 26
            static let useWidth: CGFloat = 64
            static let secondaryWidth: CGFloat = 72
            static let trailingWidth: CGFloat = 64
            static let buttonSpacing: CGFloat = 8
            static let actionsWidth = useWidth + buttonSpacing + secondaryWidth + buttonSpacing + trailingWidth
        }

        let width = max(cell.bounds.width, 440)
        let actionsStartX = width - Layout.trailingMargin - Layout.actionsWidth
        let secondaryX = actionsStartX + Layout.useWidth + Layout.buttonSpacing
        let trailingX = secondaryX + Layout.secondaryWidth + Layout.buttonSpacing

        rowControl(cell, id: "watermark-row-use")?.frame = NSRect(
            x: actionsStartX,
            y: Layout.buttonY,
            width: Layout.useWidth,
            height: Layout.buttonHeight
        )
        rowControl(cell, id: "watermark-row-unlock")?.frame = NSRect(
            x: trailingX,
            y: Layout.buttonY,
            width: Layout.trailingWidth,
            height: Layout.buttonHeight
        )
        rowControl(cell, id: "watermark-row-rename")?.frame = NSRect(
            x: secondaryX,
            y: Layout.buttonY,
            width: Layout.secondaryWidth,
            height: Layout.buttonHeight
        )
        rowControl(cell, id: "watermark-row-delete")?.frame = NSRect(
            x: trailingX,
            y: Layout.buttonY,
            width: Layout.trailingWidth,
            height: Layout.buttonHeight
        )

        if let builtInLabel = cell.viewWithTag(1007) as? NSTextField {
            builtInLabel.alignment = .left
            builtInLabel.frame = NSRect(
                x: secondaryX,
                y: 26,
                width: Layout.secondaryWidth + Layout.buttonSpacing + Layout.trailingWidth,
                height: 18
            )
        }

        let textWidth = max(120, actionsStartX - Layout.textX - Layout.textTrailingGap)
        cell.viewWithTag(1001)?.frame = NSRect(
            x: Layout.thumbnailX,
            y: 10,
            width: Layout.thumbnailSize,
            height: Layout.thumbnailSize
        )
        cell.viewWithTag(1002)?.frame = NSRect(x: Layout.textX, y: 27, width: textWidth, height: 22)
        cell.viewWithTag(1003)?.frame = NSRect(x: Layout.textX, y: 8, width: textWidth, height: 16)
    }

    @objc private func uploadWatermarks() {
        let panel = NSOpenPanel()
        panel.title = "上传水印图片"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard let window = view.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK else { return }
            var failed: [String] = []
            for url in panel.urls {
                do {
                    try self.store.addImage(from: url)
                } catch {
                    failed.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                }
            }
            self.tableView.reloadData()
            self.onChange()
            if !failed.isEmpty {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "部分水印上传失败"
                alert.informativeText = failed.joined(separator: "\n")
                alert.addButton(withTitle: "好")
                alert.runModal()
            }
        }
    }

    @objc private func useButtonClicked(_ sender: NSButton) {
        selectRow(sender.tag)
    }

    @objc private func useSelectedRow() {
        selectRow(tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow)
    }

    private func selectRow(_ row: Int) {
        let assets = store.allAssets
        guard assets.indices.contains(row), store.isUsable(id: assets[row].id) else { return }
        store.selectedID = assets[row].id
        tableView.reloadData()
        onChange()
    }

    @objc private func unlockButtonClicked(_ sender: NSButton) {
        let assets = store.allAssets
        guard assets.indices.contains(sender.tag), assets[sender.tag].id == hnyWatermarkID else { return }

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "解锁独家水印"
        alert.informativeText = "请输入解锁密码。解锁状态仅在本次打开 App 期间保留，退出后会重新锁定。"
        let passwordField = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        passwordField.placeholderString = "密码"
        alert.accessoryView = passwordField
        alert.addButton(withTitle: "解锁")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = passwordField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard store.unlockExclusiveWatermark(password: passwordField.stringValue) else {
            let errorAlert = NSAlert()
            errorAlert.alertStyle = .warning
            errorAlert.messageText = "密码不正确"
            errorAlert.informativeText = "独家水印仍保持锁定。"
            errorAlert.addButton(withTitle: "好")
            errorAlert.runModal()
            return
        }

        tableView.reloadData()
        onChange()
    }

    @objc private func renameButtonClicked(_ sender: NSButton) {
        let assets = store.allAssets
        guard assets.indices.contains(sender.tag), !assets[sender.tag].isBuiltIn else { return }
        let asset = assets[sender.tag]

        let alert = NSAlert()
        alert.messageText = "重命名水印"
        alert.informativeText = "仅修改水印库中的显示名称，不修改原始图片文件。"
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        input.stringValue = asset.name
        alert.accessoryView = input
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = input

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.rename(id: asset.id, name: input.stringValue)
        tableView.reloadData()
        onChange()
    }

    @objc private func deleteButtonClicked(_ sender: NSButton) {
        let assets = store.allAssets
        let indexedID = assets.indices.contains(sender.tag) ? assets[sender.tag].id : nil
        let resolvedID = (sender.cell?.representedObject as? String) ?? indexedID
        guard let id = resolvedID,
              store.canRemove(id: id),
              let asset = assets.first(where: { $0.id == id }) else { return }
        let isBundledDefault = asset.isBuiltIn

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "删除水印“\(asset.name)”？"
        alert.informativeText = isBundledDefault
            ? "只会从本机水印库移除，不会删除 App 安装包内的原始素材；更新或更换 Bundle ID 后可能恢复。"
            : "只会删除水印库中保存的副本，不会删除你电脑上的原始图片。"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")

        let performDelete = { [weak self] in
            guard let self else { return }
            self.store.remove(id: id)
            self.tableView.reloadData()
            self.onChange()
        }

        if let window = view.window {
            alert.beginSheetModal(for: window) { response in
                guard response == .alertFirstButtonReturn else { return }
                performDelete()
            }
        } else {
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            performDelete()
        }
    }
}

// MARK: - App 启动

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var controller: MainViewController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = MainViewController()
        self.controller = controller
        let restoreSize = NSSize(width: 1280, height: 800)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: restoreSize.width, height: restoreSize.height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = appDisplayName
        window.contentViewController = controller
        window.minSize = NSSize(width: 1140, height: 720)
        window.tabbingMode = .disallowed
        window.delegate = self
        window.center()
        if let visibleFrame = window.screen?.visibleFrame {
            window.setFrame(visibleFrame, display: false)
        }
        window.makeKeyAndOrderFront(nil)
        self.window = window

        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 \(appDisplayName)",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        controller?.importURLs(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
        window.screen?.visibleFrame ?? newFrame
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
