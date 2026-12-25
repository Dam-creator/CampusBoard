import AppKit
import CoreGraphics
import Foundation

enum IconVariant {
    case standard   // Sculpted Titanium-Obsidian + Luminous Platinum Silver
    case dark       // Deep Pitch-Carbon Obsidian + Crisp Silver Rim (iOS Dark Mode)
    case tinted     // High-Contrast Monochrome for iOS Tinted Mode
}

func makeGradient(_ colors: [(CGFloat, CGFloat)], locations: [CGFloat]) -> CGGradient {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let cgColors = colors.map { CGColor(colorSpace: cs, components: [$0.0, $0.0, $0.0, $0.1])! } as CFArray
    return CGGradient(colorsSpace: cs, colors: cgColors, locations: locations)!
}

func makeOpaqueContext(width: Int, height: Int) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    return CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
}

func renderIcon(variant: IconVariant, size: Int = 1024) -> CGImage {
    let ctx = makeOpaqueContext(width: size, height: size)
    // Top-left Y-down coordinate system (0..1024)
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: CGFloat(size) / 1024.0, y: -CGFloat(size) / 1024.0)

    let center = CGPoint(x: 512, y: 512)
    let fullRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)

    // 1. Full-bleed Architectural Obsidian Background
    switch variant {
    case .standard:
        let bg = makeGradient([(0.235, 1), (0.105, 1), (0.042, 1)], locations: [0.0, 0.52, 1.0])
        ctx.drawRadialGradient(bg, startCenter: CGPoint(x: 290, y: 200), startRadius: 15, endCenter: center, endRadius: 840, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    case .dark:
        let bg = makeGradient([(0.130, 1), (0.055, 1), (0.018, 1)], locations: [0.0, 0.55, 1.0])
        ctx.drawRadialGradient(bg, startCenter: CGPoint(x: 320, y: 210), startRadius: 15, endCenter: center, endRadius: 820, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    case .tinted:
        ctx.setFillColor(gray: 0.07, alpha: 1.0)
        ctx.fill(fullRect)
    }

    // 2. Subtle AirPointer optical silk ribbon & delicate orbital echo rings
    if variant != .tinted {
        ctx.saveGState()
        let ribbon = CGMutablePath()
        ribbon.move(to: CGPoint(x: -140, y: 270))
        ribbon.addCurve(to: CGPoint(x: 1180, y: 710), control1: CGPoint(x: 240, y: 860), control2: CGPoint(x: 760, y: 100))
        ctx.addPath(ribbon)
        ctx.setLineWidth(220)
        ctx.setStrokeColor(gray: 1.0, alpha: variant == .standard ? 0.036 : 0.022)
        ctx.strokePath()

        for i in 0..<4 {
            let r = 456.0 + CGFloat(i) * 44.0
            ctx.setStrokeColor(gray: 1.0, alpha: i == 0 ? 0.07 : 0.032)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        ctx.restoreGState()
    }

    // 3. BUPT Concentric Double-Ring Seal (expanded slightly for bolder 60px Home Screen presence)
    let outerR: CGFloat = 406
    let innerR: CGFloat = 348

    if variant != .tinted {
        ctx.saveGState()
        let wellRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
        ctx.addEllipse(in: wellRect)
        ctx.clip()
        let wellGrad = makeGradient(
            variant == .standard ? [(0.165, 1), (0.068, 1), (0.115, 1)] : [(0.095, 1), (0.036, 1), (0.068, 1)],
            locations: [0.0, 0.58, 1.0]
        )
        ctx.drawLinearGradient(wellGrad, start: CGPoint(x: 150, y: 130), end: CGPoint(x: 870, y: 890), options: [])

        // Subtle glass catchlight sheen on upper-left of inner disc
        let sheenRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)
        ctx.addEllipse(in: sheenRect)
        ctx.clip()
        let sheen = makeGradient([(1.0, 0.095), (1.0, 0.02), (1.0, 0.0)], locations: [0.0, 0.44, 0.84])
        ctx.drawLinearGradient(sheen, start: CGPoint(x: 220, y: 180), end: CGPoint(x: 640, y: 650), options: [])
        ctx.restoreGState()
    }

    func strokeMetallicRing(radius: CGFloat, lineWidth: CGFloat, bright: CGFloat, mid: CGFloat, shadowAlpha: CGFloat) {
        ctx.saveGState()
        let ringPath = CGMutablePath()
        ringPath.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        let stroked = ringPath.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
        if shadowAlpha > 0 {
            ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: CGColor(gray: 0, alpha: shadowAlpha))
        }
        ctx.addPath(stroked)
        ctx.clip()
        let grad = makeGradient([(bright, 1), (mid, 1), (bright * 0.88, 1)], locations: [0.0, 0.52, 1.0])
        ctx.drawLinearGradient(grad, start: CGPoint(x: center.x - radius, y: center.y - radius), end: CGPoint(x: center.x + radius, y: center.y + radius), options: [])
        ctx.restoreGState()
    }

    // Outer primary platinum ring
    strokeMetallicRing(
        radius: outerR,
        lineWidth: 20,
        bright: variant == .tinted ? 0.96 : 0.99,
        mid: variant == .tinted ? 0.88 : 0.64,
        shadowAlpha: variant == .tinted ? 0 : 0.52
    )

    // Refined bezel track with cardinal + precision ticks (evoking BUPT concentric seal ring)
    if variant != .tinted {
        ctx.saveGState()
        let bandR = (outerR + innerR) / 2.0
        ctx.setStrokeColor(gray: 1.0, alpha: 0.055)
        ctx.setLineWidth(outerR - innerR - 22)
        ctx.strokeEllipse(in: CGRect(x: center.x - bandR, y: center.y - bandR, width: bandR * 2, height: bandR * 2))

        for i in 0..<36 {
            let angle = CGFloat(i) * (.pi * 2.0 / 36.0)
            let isCardinal = (i % 9 == 0)
            let r1 = bandR - (isCardinal ? 11 : 5)
            let r2 = bandR + (isCardinal ? 11 : 5)
            ctx.setStrokeColor(gray: 1.0, alpha: isCardinal ? 0.52 : 0.14)
            ctx.setLineWidth(isCardinal ? 3.8 : 1.8)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1))
            ctx.addLine(to: CGPoint(x: center.x + cos(angle) * r2, y: center.y + sin(angle) * r2))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    // Inner secondary ring
    strokeMetallicRing(
        radius: innerR,
        lineWidth: 8.5,
        bright: variant == .tinted ? 0.88 : 0.82,
        mid: variant == .tinted ? 0.78 : 0.44,
        shadowAlpha: 0
    )

    // Helper: fill sculptural platinum-white path
    func fillSculptedMark(_ path: CGPath, topBright: CGFloat = 1.0, bottomBright: CGFloat = 0.82, shadow: Bool = true) {
        ctx.saveGState()
        if shadow && variant != .tinted {
            ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 22, color: CGColor(gray: 0, alpha: 0.62))
        }
        ctx.addPath(path)
        ctx.setFillColor(gray: 1.0, alpha: 1.0)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let grad = makeGradient([(topBright, 1), (bottomBright, 1)], locations: [0.0, 1.0])
        ctx.drawLinearGradient(grad, start: CGPoint(x: 220, y: 200), end: CGPoint(x: 780, y: 780), options: [])
        ctx.restoreGState()
    }

    // 4. HERO ELEMENT A: Sculpted Soaring BUPT Hongyan Wild Goose (展翅鸿雁 · 上半部)
    // Drawn in 2 crisp layered anatomical silhouettes (far wing slightly softer platinum,
    // body + sleek outstretched neck/head/beak + sweeping near wing in pure luminous white)
    // so even at 60px it reads IMMEDIATELY as a graceful soaring wild goose!

    // 4a. Far / Upper Wing (soaring high & windswept over the top arc of the circle)
    let farWing = CGMutablePath()
    farWing.move(to: CGPoint(x: 534, y: 394))  // shoulder root on upper back
    // Sweeping convex leading edge rising high toward upper-left-center
    farWing.addCurve(
        to: CGPoint(x: 378, y: 214),
        control1: CGPoint(x: 514, y: 306),
        control2: CGPoint(x: 454, y: 236)
    )
    // Razor-clean aerodynamic wingtip curving tightly into a sleek concave trailing edge
    farWing.addCurve(
        to: CGPoint(x: 404, y: 312),
        control1: CGPoint(x: 386, y: 250),
        control2: CGPoint(x: 394, y: 282)
    )
    // Graceful concave trailing edge descending cleanly into the torso
    farWing.addCurve(
        to: CGPoint(x: 460, y: 416),
        control1: CGPoint(x: 418, y: 354),
        control2: CGPoint(x: 434, y: 392)
    )
    farWing.closeSubpath()
    fillSculptedMark(farWing, topBright: 0.88, bottomBright: 0.68, shadow: true)

    // 4b. Main Body + Long Slender Neck + Distinct Wild-Goose Head & Beak + Sweeping Foreground Wing + Tapered Tail
    let bodyAndNearWing = CGMutablePath()
    // Start at razor-crisp beak tip pointing forward-right & slightly upward
    bodyAndNearWing.move(to: CGPoint(x: 772, y: 326))
    // Upper bill & subtle aerodynamic head crown
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 710, y: 318),
        control1: CGPoint(x: 752, y: 314),
        control2: CGPoint(x: 728, y: 310)
    )
    // Long, slender, streamlined S-curved neck flowing gracefully to shoulder
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 530, y: 396),
        control1: CGPoint(x: 660, y: 332),
        control2: CGPoint(x: 596, y: 368)
    )
    // Foreground wing: sweeping majestically left & gracefully arched
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 206, y: 394),
        control1: CGPoint(x: 430, y: 352),
        control2: CGPoint(x: 300, y: 344)
    )
    // Crisp pointed primary wingtip curling smoothly inward
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 344, y: 444),
        control1: CGPoint(x: 244, y: 430),
        control2: CGPoint(x: 294, y: 440)
    )
    // Trailing edge of foreground wing tucking gracefully into slim waist
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 406, y: 454),
        control1: CGPoint(x: 370, y: 444),
        control2: CGPoint(x: 390, y: 448)
    )
    // Tapered sleek wild-goose tail extending cleanly toward lower-left
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 294, y: 538),
        control1: CGPoint(x: 364, y: 482),
        control2: CGPoint(x: 324, y: 512)
    )
    // Tail underside sweeping up cleanly into streamlined aerodynamic belly & chest
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 524, y: 460),
        control1: CGPoint(x: 372, y: 526),
        control2: CGPoint(x: 454, y: 498)
    )
    // Lower chest rising smoothly into the slender throat
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 708, y: 348),
        control1: CGPoint(x: 598, y: 422),
        control2: CGPoint(x: 660, y: 376)
    )
    // Subtle chin tuck meeting beak tip cleanly
    bodyAndNearWing.addCurve(
        to: CGPoint(x: 772, y: 326),
        control1: CGPoint(x: 732, y: 342),
        control2: CGPoint(x: 754, y: 336)
    )
    bodyAndNearWing.closeSubpath()

    // Subtle dark hairline recess behind near wing root for sculptural 3D separation from far wing
    if variant != .tinted {
        ctx.saveGState()
        ctx.addPath(bodyAndNearWing)
        ctx.setStrokeColor(gray: 0.05, alpha: 0.72)
        ctx.setLineWidth(8)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }
    fillSculptedMark(bodyAndNearWing, topBright: 1.0, bottomBright: 0.86, shadow: true)

    // 5. HERO ELEMENT B: Sleek Concave Parabolic Dish Antenna & Radio Waves (抛物面天线与电磁波 · 右下方)
    let bowlCenter = CGPoint(x: 630, y: 638)
    let dishFocus  = CGPoint(x: 614, y: 622)

    // 5a. Sculpted hollow concave parabolic reflector bowl (thick at apex, cleanly tapered to rounded tips)
    let dishPath = CGMutablePath()
    let rOuter: CGFloat = 122
    let rInner: CGFloat = 94
    let startA: CGFloat = -26.0 * .pi / 180.0
    let endA: CGFloat = 116.0 * .pi / 180.0
    let midR = (rOuter + rInner) / 2.0
    let capR = (rOuter - rInner) / 2.0

    dishPath.addArc(center: bowlCenter, radius: rOuter, startAngle: startA, endAngle: endA, clockwise: false)
    dishPath.addArc(
        center: CGPoint(x: bowlCenter.x + cos(endA) * midR, y: bowlCenter.y + sin(endA) * midR),
        radius: capR, startAngle: endA, endAngle: endA + .pi, clockwise: false
    )
    dishPath.addArc(center: bowlCenter, radius: rInner, startAngle: endA, endAngle: startA, clockwise: true)
    dishPath.addArc(
        center: CGPoint(x: bowlCenter.x + cos(startA) * midR, y: bowlCenter.y + sin(startA) * midR),
        radius: capR, startAngle: startA + .pi, endAngle: startA, clockwise: false
    )
    dishPath.closeSubpath()
    fillSculptedMark(dishPath, topBright: 0.96, bottomBright: 0.76)

    // 5b. Sleek feed-horn strut + glowing emitter orb at focal point
    let strut = CGMutablePath()
    let dishApex = CGPoint(x: bowlCenter.x + cos(.pi / 4) * (rInner + 6), y: bowlCenter.y + sin(.pi / 4) * (rInner + 6))
    strut.move(to: dishApex)
    strut.addLine(to: dishFocus)
    fillSculptedMark(strut.copy(strokingWithWidth: 11.5, lineCap: .round, lineJoin: .round, miterLimit: 4), topBright: 0.92, bottomBright: 0.74)

    let feedDot = CGMutablePath()
    feedDot.addEllipse(in: CGRect(x: dishFocus.x - 20, y: dishFocus.y - 20, width: 40, height: 40))
    fillSculptedMark(feedDot, topBright: 1.0, bottomBright: 0.88)

    // 5c. Three crisp concentric radio-wave arcs pulsing upper-left toward the Hongyan
    let waveAngle: CGFloat = 225.0 * .pi / 180.0
    let waves: [(r: CGFloat, w: CGFloat, span: CGFloat, alpha: CGFloat)] = [
        (54, 12.5, 36, 0.96),
        (94, 11.5, 39, 0.72),
        (134, 10.5, 42, 0.44)
    ]
    for wave in waves {
        ctx.saveGState()
        let half = wave.span * .pi / 180.0
        let arc = CGMutablePath()
        arc.addArc(center: dishFocus, radius: wave.r, startAngle: waveAngle - half, endAngle: waveAngle + half, clockwise: false)
        let stroked = arc.copy(strokingWithWidth: wave.w, lineCap: .round, lineJoin: .round, miterLimit: 4)
        ctx.setAlpha(variant == .tinted ? min(1.0, wave.alpha + 0.16) : wave.alpha)
        fillSculptedMark(stroked, topBright: 1.0, bottomBright: 0.84, shadow: false)
        ctx.restoreGState()
    }

    return ctx.makeImage()!
}

func savePNG(_ image: CGImage, to path: String) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    try data.write(to: URL(fileURLWithPath: path))
}

func makePreviewSheet(standard: CGImage, dark: CGImage, tinted: CGImage, to path: String) throws {
    let w = 1440, h = 900
    let ctx = makeOpaqueContext(width: w, height: h)
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)

    ctx.setFillColor(gray: 0.93, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: 720, height: h))
    ctx.setFillColor(gray: 0.10, alpha: 1)
    ctx.fill(CGRect(x: 720, y: 0, width: 720, height: h))

    func drawSquircle(_ image: CGImage, in rect: CGRect, shadow: CGFloat) {
        let radius = rect.width * 0.2237
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: rect.width * 0.04), blur: rect.width * 0.09, color: CGColor(gray: 0, alpha: shadow))
        ctx.addPath(path)
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    // Light wallpaper side: Large 420px + Medium 140px + Real Home Screen 64px
    drawSquircle(standard, in: CGRect(x: 150, y: 90, width: 420, height: 420), shadow: 0.22)
    drawSquircle(standard, in: CGRect(x: 195, y: 585, width: 140, height: 140), shadow: 0.20)
    drawSquircle(standard, in: CGRect(x: 385, y: 623, width: 64, height: 64), shadow: 0.18)
    drawSquircle(tinted, in: CGRect(x: 495, y: 623, width: 64, height: 64), shadow: 0.18)

    // Dark wallpaper side: Large 420px Dark + Medium 140px Dark + 64px Standard & Dark
    drawSquircle(dark, in: CGRect(x: 870, y: 90, width: 420, height: 420), shadow: 0.55)
    drawSquircle(dark, in: CGRect(x: 915, y: 585, width: 140, height: 140), shadow: 0.50)
    drawSquircle(dark, in: CGRect(x: 1105, y: 623, width: 64, height: 64), shadow: 0.45)
    drawSquircle(standard, in: CGRect(x: 1215, y: 623, width: 64, height: 64), shadow: 0.45)

    try savePNG(ctx.makeImage()!, to: path)
}

let args = CommandLine.arguments
let outDir = args.count > 1 ? args[1] : "."
let previewPath = args.count > 2 ? args[2] : outDir + "/preview.png"

let standard = renderIcon(variant: .standard)
let dark = renderIcon(variant: .dark)
let tinted = renderIcon(variant: .tinted)

try savePNG(standard, to: outDir + "/AppIcon.png")
try savePNG(dark, to: outDir + "/AppIcon-Dark.png")
try savePNG(tinted, to: outDir + "/AppIcon-Tinted.png")
try makePreviewSheet(standard: standard, dark: dark, tinted: tinted, to: previewPath)
print("Generated refined v2 icons and preview at \(previewPath)")
