import AppKit
import Foundation

let outputPath = CommandLine.arguments.dropFirst().first ?? "/tmp/starbar-dmg-background.tiff"
let iconPath = CommandLine.arguments.dropFirst(2).first

let canvasSize = CGSize(width: 700, height: 440)
let colorSpace = CGColorSpaceCreateDeviceRGB()

let iconImage: NSImage? = {
    guard let iconPath else { return nil }
    return NSImage(contentsOfFile: iconPath)
}()

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(calibratedRed: red, green: green, blue: blue, alpha: alpha)
}

func roundedRect(_ rect: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, lineWidth: CGFloat = 1) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill()
    path.fill()
    if let stroke {
        stroke.setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }
}

func drawText(
    _ text: String,
    rect: NSRect,
    font: NSFont,
    color: NSColor,
    alignment: NSTextAlignment = .left
) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineBreakMode = .byWordWrapping
    (text as NSString).draw(
        in: rect,
        withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
    )
}

func drawPanelShadow(in context: CGContext, rect: CGRect, radius: CGFloat, opacity: CGFloat, blur: CGFloat) {
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: blur, color: NSColor.black.withAlphaComponent(opacity).cgColor)
    let path = CGPath(
        roundedRect: rect,
        cornerWidth: radius,
        cornerHeight: radius,
        transform: nil
    )
    context.setFillColor(NSColor.black.cgColor)
    context.addPath(path)
    context.fillPath()
    context.restoreGState()
}

func drawArrow(in context: CGContext) {
    let accent = color(1.0, 0.66, 0.20)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -1), blur: 7, color: accent.withAlphaComponent(0.24).cgColor)

    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 304, y: 196))
    arrow.curve(
        to: NSPoint(x: 400, y: 204),
        controlPoint1: NSPoint(x: 332, y: 222),
        controlPoint2: NSPoint(x: 366, y: 204)
    )
    accent.setStroke()
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 6
    arrow.stroke()

    let arrowHead = NSBezierPath()
    arrowHead.move(to: NSPoint(x: 400, y: 204))
    arrowHead.line(to: NSPoint(x: 382, y: 217))
    arrowHead.move(to: NSPoint(x: 400, y: 204))
    arrowHead.line(to: NSPoint(x: 382, y: 191))
    arrowHead.lineCapStyle = .round
    arrowHead.lineJoinStyle = .round
    arrowHead.lineWidth = 6
    accent.setStroke()
    arrowHead.stroke()

    context.restoreGState()
}

func drawTargetCard(_ rect: NSRect, labelWidth: CGFloat) {
    roundedRect(
        rect,
        radius: 24,
        fill: color(0.04, 0.04, 0.04, 0.36),
        stroke: NSColor.white.withAlphaComponent(0.17),
        lineWidth: 1
    )

    let topLine = NSBezierPath()
    topLine.move(to: NSPoint(x: rect.minX + 28, y: rect.maxY - 1))
    topLine.line(to: NSPoint(x: rect.maxX - 28, y: rect.maxY - 1))
    NSColor.white.withAlphaComponent(0.12).setStroke()
    topLine.lineWidth = 1
    topLine.stroke()

    roundedRect(
        NSRect(
            x: rect.midX - labelWidth / 2,
            y: rect.minY + 68,
            width: labelWidth,
            height: 30
        ),
        radius: 15,
        fill: NSColor.white.withAlphaComponent(0.30),
        stroke: NSColor.white.withAlphaComponent(0.12),
        lineWidth: 1
    )
}

func render(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(canvasSize.width * scale),
        pixelsHigh: Int(canvasSize.height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = canvasSize

    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context

    let cgContext = context.cgContext
    cgContext.setAllowsAntialiasing(true)
    cgContext.setShouldAntialias(true)
    cgContext.setAllowsFontSmoothing(true)
    cgContext.setShouldSmoothFonts(true)

    let backgroundGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            color(0.045, 0.047, 0.052).cgColor,
            color(0.080, 0.070, 0.060).cgColor,
            color(0.035, 0.035, 0.038).cgColor
        ] as CFArray,
        locations: [0, 0.58, 1]
    )!
    cgContext.drawLinearGradient(
        backgroundGradient,
        start: CGPoint(x: 0, y: canvasSize.height),
        end: CGPoint(x: canvasSize.width, y: 0),
        options: []
    )

    // Subtle Starlink orbit lines, kept quiet so Finder icons remain the focus.
    cgContext.saveGState()
    cgContext.translateBy(x: 558, y: 314)
    cgContext.rotate(by: -0.17)
    for index in 0..<5 {
        let inset = CGFloat(index) * 25
        let rect = NSRect(
            x: -220 + inset / 2,
            y: -82 + inset / 3,
            width: 440 - inset,
            height: 164 - inset / 1.85
        )
        let path = NSBezierPath(ovalIn: rect)
        NSColor.white.withAlphaComponent(0.025 + CGFloat(index) * 0.008).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
    cgContext.restoreGState()

    let panelRect = CGRect(x: 28, y: 30, width: canvasSize.width - 56, height: canvasSize.height - 60)
    drawPanelShadow(in: cgContext, rect: panelRect, radius: 30, opacity: 0.34, blur: 24)
    roundedRect(
        panelRect,
        radius: 30,
        fill: NSColor.white.withAlphaComponent(0.060),
        stroke: NSColor.white.withAlphaComponent(0.15),
        lineWidth: 1
    )

    let headerIconRect = NSRect(x: 54, y: 331, width: 66, height: 66)
    if let iconImage {
        roundedRect(
            headerIconRect.insetBy(dx: -1, dy: -1),
            radius: 15,
            fill: NSColor.black.withAlphaComponent(0.24),
            stroke: NSColor.white.withAlphaComponent(0.16),
            lineWidth: 1
        )
        iconImage.draw(
            in: headerIconRect,
            from: NSRect(origin: .zero, size: iconImage.size),
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
    }

    drawText(
        "StarBar",
        rect: NSRect(x: 140, y: 360, width: 260, height: 38),
        font: .systemFont(ofSize: 31, weight: .bold),
        color: color(0.98, 0.98, 0.96)
    )
    drawText(
        "Install the signed menu bar companion for Starlink.",
        rect: NSRect(x: 142, y: 335, width: 390, height: 24),
        font: .systemFont(ofSize: 15, weight: .medium),
        color: color(0.86, 0.83, 0.78, 0.78)
    )

    drawText(
        "Drag StarBar into Applications",
        rect: NSRect(x: 0, y: 286, width: canvasSize.width, height: 34),
        font: .systemFont(ofSize: 22, weight: .bold),
        color: color(1.0, 0.75, 0.31),
        alignment: .center
    )

    let leftTarget = NSRect(x: 76, y: 60, width: 208, height: 214)
    let rightTarget = NSRect(x: 416, y: 60, width: 208, height: 214)
    drawTargetCard(leftTarget, labelWidth: 128)
    drawTargetCard(rightTarget, labelWidth: 142)
    drawArrow(in: cgContext)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let rep1x = render(scale: 1)
let rep2x = render(scale: 2)

let outputURL = URL(fileURLWithPath: outputPath)
let outputExtension = outputURL.pathExtension.lowercased()
let data: Data?

if outputExtension == "png" {
    data = rep2x.representation(using: .png, properties: [:])
} else {
    let image = NSImage(size: canvasSize)
    image.addRepresentation(rep1x)
    image.addRepresentation(rep2x)
    data = image.tiffRepresentation
}

guard let data else {
    fputs("error: failed to render installer background\n", stderr)
    exit(1)
}

try data.write(to: outputURL)
