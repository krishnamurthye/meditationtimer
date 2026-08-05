#!/usr/bin/env swift

import Foundation
import CoreGraphics
import ImageIO

let size = 1024
let outputPath = "/Users/rivac/workspace/meditation/MeditationTimer/MeditationTimer/Assets.xcassets/AppIcon.appiconset/icon.png"

// MARK: - Canvas setup

guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
          data: nil,
          width: size,
          height: size,
          bitsPerComponent: 8,
          bytesPerRow: 0,
          space: colorSpace,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
    print("Failed to create CGContext")
    exit(1)
}

let s = CGFloat(size)

// MARK: - Background: very dark teal-to-black radial gradient

let bgColors: [CGFloat] = [
    // center: dark teal  (r, g, b, a)
    0.04, 0.14, 0.16, 1.0,
    // edge: near-black
    0.01, 0.04, 0.05, 1.0
]
let bgLocations: [CGFloat] = [0.0, 1.0]

guard let bgGradient = CGGradient(
    colorSpace: colorSpace,
    colorComponents: bgColors,
    locations: bgLocations,
    count: 2
) else {
    print("Failed to create background gradient")
    exit(1)
}

let center = CGPoint(x: s / 2, y: s / 2)
context.drawRadialGradient(
    bgGradient,
    startCenter: center, startRadius: 0,
    endCenter: center,   endRadius: s * 0.72,
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
)

// MARK: - Helper: draw a rounded-petal path
// Each lotus petal is an elongated ellipse rotated around the centre.

func addPetalPath(in ctx: CGContext, center: CGPoint, petalLength: CGFloat, petalWidth: CGFloat, angle: CGFloat) {
    // Petal tip offset from center
    let tipOffset = petalLength * 0.55
    let tipX = center.x + cos(angle) * tipOffset
    let tipY = center.y + sin(angle) * tipOffset
    let baseX = center.x - cos(angle) * (petalLength * 0.45)
    let baseY = center.y - sin(angle) * (petalLength * 0.45)

    // Control points perpendicular to petal axis
    let perp = angle + .pi / 2
    let cp1X = center.x + cos(angle) * (petalLength * 0.1) + cos(perp) * petalWidth
    let cp1Y = center.y + sin(angle) * (petalLength * 0.1) + sin(perp) * petalWidth
    let cp2X = center.x + cos(angle) * (petalLength * 0.1) - cos(perp) * petalWidth
    let cp2Y = center.y + sin(angle) * (petalLength * 0.1) - sin(perp) * petalWidth

    ctx.move(to: CGPoint(x: baseX, y: baseY))
    ctx.addCurve(
        to: CGPoint(x: tipX, y: tipY),
        control1: CGPoint(x: cp1X, y: cp1Y),
        control2: CGPoint(x: tipX, y: tipY)
    )
    ctx.addCurve(
        to: CGPoint(x: baseX, y: baseY),
        control1: CGPoint(x: tipX, y: tipY),
        control2: CGPoint(x: cp2X, y: cp2Y)
    )
    ctx.closePath()
}

// MARK: - Outer glow ring (soft halo behind the lotus)

context.saveGState()
let glowColors: [CGFloat] = [
    0.25, 0.78, 0.82, 0.18,   // soft teal, semi-transparent
    0.10, 0.55, 0.62, 0.0     // fade out
]
let glowLocations: [CGFloat] = [0.0, 1.0]
if let glowGradient = CGGradient(
    colorSpace: colorSpace,
    colorComponents: glowColors,
    locations: glowLocations,
    count: 2
) {
    context.drawRadialGradient(
        glowGradient,
        startCenter: center, startRadius: s * 0.20,
        endCenter: center,   endRadius: s * 0.48,
        options: []
    )
}
context.restoreGState()

// MARK: - Lotus flower

let petalCount  = 8
let outerLength = s * 0.30
let outerWidth  = s * 0.075
let innerLength = s * 0.18
let innerWidth  = s * 0.048
let innerOffset = s * 0.06   // inner ring is rotated half-step and moved slightly inward

// Petal fill gradient: teal centre → lighter teal tip
let petalFillColors: [CGFloat] = [
    0.22, 0.82, 0.88, 0.92,   // bright teal core
    0.55, 0.92, 0.96, 0.55    // lighter, more transparent tip
]
let petalFillLocations: [CGFloat] = [0.0, 1.0]
guard let petalGradient = CGGradient(
    colorSpace: colorSpace,
    colorComponents: petalFillColors,
    locations: petalFillLocations,
    count: 2
) else {
    print("Failed to create petal gradient")
    exit(1)
}

// Stroke color: bright cyan, semi-transparent
let strokeR: CGFloat = 0.40
let strokeG: CGFloat = 0.90
let strokeB: CGFloat = 0.95
let strokeA: CGFloat = 0.55

// --- Outer petals ---
for i in 0..<petalCount {
    let angle = CGFloat(i) * (2 * .pi / CGFloat(petalCount)) - .pi / 2

    context.saveGState()

    // Clip to petal shape for gradient fill
    context.beginPath()
    addPetalPath(in: context, center: center, petalLength: outerLength, petalWidth: outerWidth, angle: angle)
    context.clip()

    // Gradient flows from base to tip along the petal axis
    let basePoint = CGPoint(
        x: center.x - cos(angle) * (outerLength * 0.45),
        y: center.y - sin(angle) * (outerLength * 0.45)
    )
    let tipPoint = CGPoint(
        x: center.x + cos(angle) * (outerLength * 0.55),
        y: center.y + sin(angle) * (outerLength * 0.55)
    )
    context.drawLinearGradient(petalGradient, start: basePoint, end: tipPoint, options: [])

    context.restoreGState()

    // Stroke outline
    context.beginPath()
    addPetalPath(in: context, center: center, petalLength: outerLength, petalWidth: outerWidth, angle: angle)
    context.setStrokeColor(red: strokeR, green: strokeG, blue: strokeB, alpha: strokeA)
    context.setLineWidth(1.5)
    context.strokePath()
}

// --- Inner petals (rotated half-step, slightly smaller) ---
for i in 0..<petalCount {
    let angle = CGFloat(i) * (2 * .pi / CGFloat(petalCount)) - .pi / 2 + (.pi / CGFloat(petalCount))
    let innerCenter = CGPoint(
        x: center.x + cos(angle) * innerOffset * 0.0,
        y: center.y + sin(angle) * innerOffset * 0.0
    )

    context.saveGState()

    context.beginPath()
    addPetalPath(in: context, center: innerCenter, petalLength: innerLength, petalWidth: innerWidth, angle: angle)
    context.clip()

    let basePoint = CGPoint(
        x: innerCenter.x - cos(angle) * (innerLength * 0.45),
        y: innerCenter.y - sin(angle) * (innerLength * 0.45)
    )
    let tipPoint = CGPoint(
        x: innerCenter.x + cos(angle) * (innerLength * 0.55),
        y: innerCenter.y + sin(angle) * (innerLength * 0.55)
    )
    context.drawLinearGradient(petalGradient, start: basePoint, end: tipPoint, options: [])

    context.restoreGState()

    context.beginPath()
    addPetalPath(in: context, center: innerCenter, petalLength: innerLength, petalWidth: innerWidth, angle: angle)
    context.setStrokeColor(red: strokeR, green: strokeG, blue: strokeB, alpha: strokeA * 0.8)
    context.setLineWidth(1.2)
    context.strokePath()
}

// MARK: - Center circle (stamen)

let stamRadius = s * 0.048
let stamColors: [CGFloat] = [
    0.60, 0.96, 1.00, 1.0,   // bright centre
    0.18, 0.72, 0.80, 0.9    // slightly darker edge
]
let stamLocations: [CGFloat] = [0.0, 1.0]
if let stamGradient = CGGradient(
    colorSpace: colorSpace,
    colorComponents: stamColors,
    locations: stamLocations,
    count: 2
) {
    context.saveGState()
    context.beginPath()
    context.addEllipse(in: CGRect(
        x: center.x - stamRadius,
        y: center.y - stamRadius,
        width: stamRadius * 2,
        height: stamRadius * 2
    ))
    context.clip()
    context.drawRadialGradient(
        stamGradient,
        startCenter: center, startRadius: 0,
        endCenter: center,   endRadius: stamRadius,
        options: []
    )
    context.restoreGState()
}

// MARK: - Thin decorative ring around the lotus

context.beginPath()
context.addEllipse(in: CGRect(
    x: center.x - s * 0.345,
    y: center.y - s * 0.345,
    width: s * 0.69,
    height: s * 0.69
))
context.setStrokeColor(red: 0.25, green: 0.75, blue: 0.82, alpha: 0.22)
context.setLineWidth(2.0)
context.strokePath()

// MARK: - Subtle inner vignette (darken corners for depth)

let vigColors: [CGFloat] = [
    0.0, 0.0, 0.0, 0.0,     // transparent centre
    0.0, 0.0, 0.0, 0.55     // dark edge
]
let vigLocations: [CGFloat] = [0.0, 1.0]
if let vigGradient = CGGradient(
    colorSpace: colorSpace,
    colorComponents: vigColors,
    locations: vigLocations,
    count: 2
) {
    context.drawRadialGradient(
        vigGradient,
        startCenter: center, startRadius: s * 0.35,
        endCenter: center,   endRadius: s * 0.72,
        options: [.drawsAfterEndLocation]
    )
}

// MARK: - Export PNG

guard let cgImage = context.makeImage() else {
    print("Failed to create CGImage")
    exit(1)
}

let url = URL(fileURLWithPath: outputPath)
guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
    print("Failed to create image destination at \(outputPath)")
    exit(1)
}

CGImageDestinationAddImage(destination, cgImage, nil)
guard CGImageDestinationFinalize(destination) else {
    print("Failed to write PNG")
    exit(1)
}

print("Icon written to \(outputPath)")
