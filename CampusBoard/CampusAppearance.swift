import SwiftUI

enum CampusPalette {
    private static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    static func canvas(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x08090C : 0xECEEF2) }
    static func surface(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x15171E : 0xFAFBFC) }
    static func tonal(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x1F222A : 0xE5E8EE) }
    static func core(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x1F222A : 0xDFE2E8) }
    static func ink(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xEEF0F5 : 0x111215) }
    static func muted(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x868A95 : 0x6E727C) }
    static func border(_ s: ColorScheme) -> Color { s == .dark ? .white.opacity(0.11) : .black.opacity(0.07) }
    static func hairline(_ s: ColorScheme) -> Color { s == .dark ? .white.opacity(0.085) : ink(s).opacity(0.08) }
    /// Converged satin silver pill accent in dark mode; pure carbon in light mode.
    static func pillFill(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xCFD2DA : 0x111215) }
    static func pillInk(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x101115 : 0xFFFFFF) }
    /// Hero surface text: soft crisp light on both Light Carbon and Dark Smoked Titanium.
    static func heroInk(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xF0F1F5 : 0xFFFFFF) }
    static func heroMuted(_ s: ColorScheme) -> Color { heroInk(s).opacity(s == .dark ? 0.68 : 0.70) }
    static func heroBadgeBg(_ s: ColorScheme) -> Color { .white.opacity(s == .dark ? 0.15 : 0.17) }
    static func heroBadgeInk(_ s: ColorScheme) -> Color { heroInk(s) }
    static var carbon: LinearGradient {
        LinearGradient(colors: [rgb(0x23262C), rgb(0x101216)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var smokedTitanium: LinearGradient {
        LinearGradient(colors: [rgb(0x2E323C), rgb(0x1E2128), rgb(0x16181E)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var primaryTileDark: LinearGradient {
        LinearGradient(colors: [rgb(0x343843), rgb(0x23262F)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Pure monochrome liquid-glass ambient backdrop (zero chromatic color, subtle optical silver light refraction).
struct CampusBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(white: 0.055), Color(white: 0.032), Color(white: 0.05)]
                    : [Color(white: 0.915), Color(white: 0.962), Color(white: 0.905)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !opaque {
                RadialGradient(
                    colors: [.white.opacity(dark ? 0.065 : 0.78), .clear],
                    center: UnitPoint(x: 0.18, y: 0.06),
                    startRadius: 16,
                    endRadius: 360
                )
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    var ribbon = Path()
                    ribbon.move(to: CGPoint(x: -0.25 * w, y: 0.22 * h))
                    ribbon.addCurve(
                        to: CGPoint(x: 1.25 * w, y: 0.48 * h),
                        control1: CGPoint(x: 0.22 * w, y: 0.72 * h),
                        control2: CGPoint(x: 0.78 * w, y: 0.02 * h)
                    )
                    context.stroke(
                        ribbon,
                        with: .linearGradient(
                            Gradient(colors: [
                                .white.opacity(dark ? 0.055 : 0.72),
                                .white.opacity(dark ? 0.015 : 0.18),
                                .white.opacity(dark ? 0.05 : 0.68)
                            ]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: w, y: 0.7 * h)
                        ),
                        lineWidth: w * 0.22
                    )
                }
                .blur(radius: 26)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Sculpted Monochrome Liquid Glass surface used across all Bento tiles, cards, and floating bars.
struct CampusGlass: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    let radius: CGFloat
    var raised = false
    var floating = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        ZStack {
            if opaque {
                shape.fill(CampusPalette.surface(scheme))
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    LinearGradient(
                        colors: [
                            CampusPalette.surface(scheme).opacity(dark ? (raised ? 0.74 : 0.64) : (raised ? 0.86 : 0.74)),
                            CampusPalette.surface(scheme).opacity(dark ? 0.52 : 0.56)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                // Top liquid specular reflection
                shape.fill(
                    LinearGradient(
                        colors: [.white.opacity(dark ? 0.10 : 0.62), .clear, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                // Inner glass refraction highlight
                shape.inset(by: 0.9).strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(dark ? 0.10 : 0.72),
                            .clear,
                            .white.opacity(dark ? 0.04 : 0.28)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
            }
            // Outer beveled liquid glass rim
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        .white.opacity(dark ? 0.22 : 0.96),
                        CampusPalette.ink(scheme).opacity(dark ? 0.08 : 0.07),
                        .white.opacity(dark ? 0.08 : 0.58)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.85
            )
        }
        .shadow(
            color: .black.opacity(floating ? (dark ? 0.42 : 0.11) : (dark ? 0.24 : 0.055)),
            radius: floating ? 15 : (raised ? 9 : 12),
            y: floating ? 6 : 4
        )
        .accessibilityHidden(true)
    }
}

typealias CampusSurface = CampusGlass

struct CampusHairline: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { CampusPalette.hairline(scheme).frame(height: 0.5).accessibilityHidden(true) }
}

/// Sculpted Carbon (Light) / Smoked Brushed Titanium Liquid Glass (Dark) hero card.
struct CampusHeroSurface: View {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 24
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        ZStack {
            if dark {
                shape.fill(CampusPalette.smokedTitanium)
                shape.fill(
                    RadialGradient(
                        colors: [.white.opacity(0.11), .clear],
                        center: UnitPoint(x: 0.86, y: 0.10),
                        startRadius: 6,
                        endRadius: 190
                    )
                )
            } else {
                shape.fill(CampusPalette.carbon)
                shape.fill(
                    RadialGradient(
                        colors: [.white.opacity(0.12), .clear],
                        center: UnitPoint(x: 0.85, y: 0.08),
                        startRadius: 6,
                        endRadius: 180
                    )
                )
            }
            // Subtle liquid glass top edge gleam
            shape.fill(
                LinearGradient(
                    colors: [.white.opacity(dark ? 0.09 : 0.10), .clear, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(dark ? 0.26 : 0.24), .white.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        }
        .shadow(color: .black.opacity(dark ? 0.46 : 0.18), radius: 15, y: 6)
        .accessibilityHidden(true)
    }
}

typealias CampusObsidianSurface = CampusHeroSurface

private struct HeroModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let inset: CGFloat
    func body(content: Content) -> some View {
        content.padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(CampusPalette.heroInk(scheme), CampusPalette.heroMuted(scheme))
            .tint(CampusPalette.heroInk(scheme))
            .background { CampusHeroSurface() }
    }
}

extension View {
    func obsidian(_ inset: CGFloat = 19) -> some View { modifier(HeroModifier(inset: inset)) }
    func glassCard(_ inset: CGFloat = 16) -> some View {
        padding(inset).frame(maxWidth: .infinity, alignment: .leading).background { CampusSurface(radius: 22) }
    }
}

struct HeroBadge: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .bold, design: .monospaced)).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 4.5)
            .foregroundStyle(CampusPalette.heroBadgeInk(scheme))
            .background(CampusPalette.heroBadgeBg(scheme), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.6) }
    }
}

struct CampusEyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(0.8).foregroundStyle(.secondary)
    }
}

struct CampusHeader<Action: View>: View {
    let title: String
    let eyebrow: String?
    @ViewBuilder let action: () -> Action

    init(title: String, eyebrow: String? = nil, @ViewBuilder action: @escaping () -> Action) {
        self.title = title
        self.eyebrow = eyebrow
        self.action = action
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if let eyebrow, !eyebrow.isEmpty {
                    HStack(spacing: 6) {
                        Circle().frame(width: 6, height: 6)
                        CampusEyebrow(text: eyebrow).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                Text(title).font(.system(size: 30, weight: .bold)).minimumScaleFactor(0.82)
                    .lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 4)
            HStack(spacing: 8) { action() }
        }
    }
}

struct CampusRoundIcon: View {
    let icon: String
    var dot = false
    var body: some View {
        Image(systemName: icon).font(.system(size: 16.5, weight: .medium))
            .frame(width: 40, height: 40).background { CampusGlass(radius: 20, raised: true) }
            .overlay(alignment: .topTrailing) {
                if dot { Circle().frame(width: 7.5, height: 7.5).padding(2) }
            }
            .contentShape(.interaction, Circle().inset(by: -3))
    }
}

struct CampusActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).multilineTextAlignment(.center)
            .padding(.horizontal, 20).frame(minHeight: 46)
            .foregroundStyle(CampusPalette.pillInk(scheme))
            .background(CampusPalette.pillFill(scheme), in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.74 : 1) : 0.42)
    }
}

struct CampusChip: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var active = false
    var small = false
    var body: some View {
        Text(text).font(.system(size: small ? 11 : 13, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, small ? 8.5 : 12).padding(.vertical, small ? 4 : 7)
            .foregroundStyle(active ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme))
            .background {
                if active {
                    Capsule().fill(CampusPalette.pillFill(scheme))
                } else {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay { Capsule().fill(CampusPalette.surface(scheme).opacity(scheme == .dark ? 0.48 : 0.58)) }
                        .overlay { Capsule().strokeBorder(CampusPalette.border(scheme), lineWidth: 0.7) }
                }
            }
    }
}

struct CampusUnderlineTabs<Value: Hashable>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 22) {
            ForEach(values, id: \.self) { value in
                let active = selection == value
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { selection = value }
                } label: {
                    Text(title(value)).font(.system(size: 15, weight: active ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.75).padding(.vertical, 10)
                        .foregroundStyle(active ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme))
                        .overlay(alignment: .bottom) {
                            if active { Capsule().frame(height: 2.2).matchedGeometryEffect(id: "line", in: ns) }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            }
        }.frame(maxWidth: .infinity, alignment: .leading).background(alignment: .bottom) { CampusHairline() }
    }
}

struct CampusSegmentedBar<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var body: some View {
        HStack(spacing: 5) {
            ForEach(values, id: \.self) { item in
                Button { selection = item } label: {
                    CampusChip(text: title(item), active: selection == item)
                }.buttonStyle(.plain).accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }
    }
}

struct CampusSearch: View {
    @Binding var query: String
    let prompt: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $query).autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty { Button("清除", systemImage: "xmark.circle.fill") { query = "" }.labelStyle(.iconOnly) }
        }.font(.body).padding(.horizontal, 16).frame(height: 44).background { CampusGlass(radius: 22, raised: true) }
    }
}

struct AddTaskButton: View {
    @State private var feedback: String?
    var compact = false
    let action: () -> Bool
    var body: some View {
        Button {
            let added = action()
            feedback = compact ? (added ? "已加入" : "已存在") : (added ? "已加入待办" : "已在待办中")
        } label: {
            Label(feedback ?? (compact ? "待办" : "加入待办"),
                  systemImage: feedback == nil ? (compact ? "plus" : "plus.circle") : "checkmark.circle")
        }.font(compact ? .footnote.bold() : .subheadline.weight(.semibold))
    }
}

/// In-memory cached representative news cover image loader (auto-skips decorative thin banners & tiny icons).
final class CampusImageCache {
    static let shared = CampusImageCache()
    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 90
        c.totalCostLimit = 45 * 1024 * 1024
        return c
    }()
    func image(for key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func store(_ image: UIImage, for key: String) {
        let cost = Int(image.size.width * image.size.height * 4)
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }
}

struct CampusCoverImage: View {
    @Environment(\.colorScheme) private var scheme
    let candidates: [URL]
    var height: CGFloat = 176

    @State private var loaded: UIImage?
    @State private var failed = false

    private var cacheKey: String { candidates.first?.absoluteString ?? "" }

    var body: some View {
        Group {
            if let image = loaded {
                Color.clear
                    .frame(height: height)
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(scheme == .dark ? 0.20 : 0.72), CampusPalette.border(scheme)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.7
                            )
                    }
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            } else if !failed && !candidates.isEmpty {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(CampusPalette.tonal(scheme).opacity(0.45))
                    .frame(height: height)
                    .overlay {
                        Image(systemName: "photo")
                            .font(.title3.weight(.light))
                            .foregroundStyle(.secondary.opacity(0.45))
                    }
            }
        }
        .task(id: cacheKey) {
            guard !candidates.isEmpty else { failed = true; return }
            if let cached = CampusImageCache.shared.image(for: cacheKey) {
                loaded = cached
                return
            }
            for url in candidates {
                guard !Task.isCancelled else { return }
                var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
                req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let img = UIImage(data: data) {
                    let w = img.size.width * img.scale
                    let h = img.size.height * img.scale
                    guard w >= 160, h >= 95 else { continue }
                    let ratio = w / max(1, h)
                    // Skip ultra-thin WeChat decorative divider strips (>4.2:1)
                    if ratio > 4.2 { continue }
                    CampusImageCache.shared.store(img, for: cacheKey)
                    loaded = img
                    return
                }
            }
            failed = true
        }
    }
}
