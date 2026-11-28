import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

let green = NSColor(red: 0.39, green: 0.91, blue: 0.49, alpha: 1)
let ink = NSColor(red: 0.92, green: 0.93, blue: 0.90, alpha: 1)

func text(_ value: String, centerX: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byClipping
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    let width = (value as NSString).size(withAttributes: attributes).width
    (value as NSString).draw(at: NSPoint(x: centerX - width / 2, y: y), withAttributes: attributes)
}

func makeArtwork(name: String, width: Int, height: Int, layout: () -> Void) {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fatalError("Could not create image context")
    }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)

    NSColor(red: 0.025, green: 0.032, blue: 0.031, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    let background = NSBezierPath()
    background.move(to: NSPoint(x: 0, y: CGFloat(height) * 0.78))
    background.line(to: NSPoint(x: CGFloat(width) * 0.52, y: 0))
    background.line(to: NSPoint(x: CGFloat(width) * 0.72, y: 0))
    background.line(to: NSPoint(x: CGFloat(width) * 0.20, y: CGFloat(height)))
    background.line(to: NSPoint(x: 0, y: CGFloat(height)))
    background.close()
    NSColor(red: 0.045, green: 0.066, blue: 0.060, alpha: 1).setFill()
    background.fill()

    let line = NSBezierPath()
    line.move(to: NSPoint(x: CGFloat(width) * 0.14, y: CGFloat(height)))
    line.line(to: NSPoint(x: CGFloat(width) * 0.66, y: 0))
    line.lineWidth = 3
    NSColor(red: 0.14, green: 0.25, blue: 0.19, alpha: 1).setStroke()
    line.stroke()

    layout()
    NSGraphicsContext.restoreGraphicsState()

    guard let result = context.makeImage(),
          let data = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:]) else {
        fatalError("Could not encode artwork")
    }
    try! data.write(to: root.appendingPathComponent("AppStore/\(name).png"))
    print("Created AppStore/\(name).png (\(width) x \(height))")
}

makeArtwork(name: "product-page-header", width: 3840, height: 1646) {
    text("SCOREBOARD - GO", centerX: 1920, y: 550, size: 82, weight: .heavy, color: ink)
    text("KEEP THE", centerX: 1920, y: 680, size: 170, weight: .black, color: ink)
    text("GAME MOVING.", centerX: 1920, y: 870, size: 170, weight: .black, color: green)
}

makeArtwork(name: "search-results", width: 3840, height: 2560) {
    text("SCOREBOARD - GO", centerX: 1920, y: 940, size: 100, weight: .heavy, color: ink)
    text("KEEP THE", centerX: 1920, y: 1100, size: 220, weight: .black, color: ink)
    text("GAME MOVING.", centerX: 1920, y: 1340, size: 220, weight: .black, color: green)
}