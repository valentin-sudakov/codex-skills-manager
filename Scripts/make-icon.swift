import AppKit
import CoreGraphics
import Foundation

let output = CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon-1024.png"
let size = 1024
guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Не удалось создать изображение иконки")
}

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}
func rounded(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}
func fill(_ rect: CGRect, radius: CGFloat, color: CGColor) {
    context.addPath(rounded(rect, radius: radius))
    context.setFillColor(color)
    context.fillPath()
}

let frame = CGRect(x: 42, y: 42, width: 940, height: 940)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 35, color: color(9, 23, 50, 0.35))
context.addPath(rounded(frame, radius: 215))
context.setFillColor(color(25, 42, 84))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(rounded(frame, radius: 215))
context.clip()
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(24, 46, 100), color(20, 95, 163), color(30, 156, 191)] as CFArray, locations: [0, 0.65, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 940), end: CGPoint(x: 920, y: 100), options: [])
context.setStrokeColor(color(255, 255, 255, 0.22))
context.setLineWidth(5)
context.addPath(rounded(frame.insetBy(dx: 12, dy: 12), radius: 203))
context.strokePath()
context.restoreGState()

// One central skill branches into two smaller skills.
context.setStrokeColor(color(192, 237, 255, 0.9))
context.setLineWidth(35)
context.setLineCap(.round)
context.setLineJoin(.round)
context.move(to: CGPoint(x: 490, y: 512))
context.addLine(to: CGPoint(x: 610, y: 512))
context.addLine(to: CGPoint(x: 610, y: 700))
context.addLine(to: CGPoint(x: 704, y: 700))
context.move(to: CGPoint(x: 610, y: 512))
context.addLine(to: CGPoint(x: 610, y: 315))
context.addLine(to: CGPoint(x: 704, y: 315))
context.strokePath()

for rect in [CGRect(x: 135, y: 388, width: 350, height: 248),
             CGRect(x: 702, y: 600, width: 195, height: 195),
             CGRect(x: 702, y: 220, width: 195, height: 195)] {
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(2, 26, 60, 0.3))
    fill(rect, radius: rect.width > 300 ? 54 : 42, color: color(248, 252, 255))
    context.restoreGState()
}

fill(CGRect(x: 185, y: 552, width: 120, height: 25), radius: 12, color: color(64, 116, 179))
fill(CGRect(x: 185, y: 488, width: 245, height: 24), radius: 12, color: color(179, 205, 229))
fill(CGRect(x: 185, y: 438, width: 190, height: 24), radius: 12, color: color(179, 205, 229))
for center in [CGPoint(x: 800, y: 698), CGPoint(x: 800, y: 318)] {
    context.setFillColor(color(47, 117, 180))
    context.fillEllipse(in: CGRect(x: center.x - 36, y: center.y - 36, width: 72, height: 72))
}

guard let image = context.makeImage() else { fatalError("Иконка не создана") }
let rep = NSBitmapImageRep(cgImage: image)
guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("PNG не создан") }
try FileManager.default.createDirectory(at: URL(fileURLWithPath: output).deletingLastPathComponent(), withIntermediateDirectories: true)
try data.write(to: URL(fileURLWithPath: output))
