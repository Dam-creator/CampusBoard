import SwiftUI

enum CampusPalette {
    private static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    static func canvas(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x090A0D : 0xF0F1F3) }
    static func surface(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x131419 : 0xFAFBFC) }
    static func tonal(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x1D1F26 : 0xE6E8EC) }
    static func core(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x1D1F26 : 0xDFE1E6) }
    static func ink(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xECEEF3 : 0x111215) }
    static func muted(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x7E818B : 0x747780) }
    static func border(_ s: ColorScheme) -> Color { s == .dark ? .white.opacity(0.075) : .black.opacity(0.06) }
    static func hairline(_ s: ColorScheme) -> Color { s == .dark ? .white.opacity(0.075) : ink(s).opacity(0.075) }
    /// Satin silver pill accent in dark mode (converged low-glare); pure carbon ink in light mode.
    static func pillFill(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xCFD2DA : 0x111215) }
    static func pillInk(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0x101115 : 0xFFFFFF) }
    /// Hero surface text: always soft crisp light on both Light Carbon & Dark Smoked Titanium.
    static func heroInk(_ s: ColorScheme) -> Color { rgb(s == .dark ? 0xF0F1F5 : 0xFFFFFF) }
    static func heroMuted(_ s: ColorScheme) -> Color { heroInk(s).opacity(s == .dark ? 0.66 : 0.68) }
    static func heroBadgeBg(_ s: ColorScheme) -> Color { .white.opacity(s == .dark ? 0.14 : 0.16) }
    static func heroBadgeInk(_ s: ColorScheme) -> Color { heroInk(s) }
    static var carbon: LinearGradient {
        LinearGradient(colors: [rgb(0x212328), rgb(0x101114)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var smokedTitanium: LinearGradient {
        LinearGradient(colors: [rgb(0x2C2F38), rgb(0x1E2027), rgb(0x17191F)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var primaryTileDark: LinearGradient {
        LinearGradient(colors: [rgb(0x323640), rgb(0x23262E)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct CampusBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        CampusPalette.canvas(scheme).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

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
            if floating && !opaque { shape.fill(.ultraThinMaterial) }
            shape.fill(CampusPalette.surface(scheme).opacity(floating && !opaque ? 0.84 : 1))
            shape.strokeBorder(CampusPalette.border(scheme), lineWidth: dark ? 0.7 : 0.6)
        }
        .shadow(color: .black.opacity(floating ? (dark ? 0.4 : 0.11) : (dark ? 0 : 0.04)),
                radius: floating ? 14 : 10, y: 4)
        .accessibilityHidden(true)
    }
}

typealias CampusSurface = CampusGlass

struct CampusHairline: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { CampusPalette.hairline(scheme).frame(height: 0.5).accessibilityHidden(true) }
}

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
                    RadialGradient(colors: [.white.opacity(0.10), .clear],
                                   center: UnitPoint(x: 0.86, y: 0.12),
                                   startRadius: 4, endRadius: 180)
                )
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.09)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.9
                )
            } else {
                shape.fill(CampusPalette.carbon)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .clear],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            }
        }
        .shadow(color: .black.opacity(dark ? 0.45 : 0.16), radius: 14, y: 6)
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
    func obsidian(_ inset: CGFloat = 18) -> some View { modifier(HeroModifier(inset: inset)) }
    func glassCard(_ inset: CGFloat = 15) -> some View {
        padding(inset).frame(maxWidth: .infinity, alignment: .leading).background { CampusSurface(radius: 20) }
    }
}

struct HeroBadge: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold, design: .monospaced)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(CampusPalette.heroBadgeInk(scheme))
            .background(CampusPalette.heroBadgeBg(scheme), in: Capsule())
    }
}

struct CampusEyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(0.75).foregroundStyle(.secondary)
    }
}

struct CampusHeader<Action: View>: View {
    let title: String
    let eyebrow: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Circle().frame(width: 6, height: 6)
                    CampusEyebrow(text: eyebrow).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(title).font(.system(size: 28, weight: .bold)).minimumScaleFactor(0.8)
                    .lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { action() }
        }
    }
}

struct CampusRoundIcon: View {
    let icon: String
    var dot = false
    var body: some View {
        Image(systemName: icon).font(.system(size: 15, weight: .medium))
            .frame(width: 36, height: 36).background { CampusGlass(radius: 18) }
            .overlay(alignment: .topTrailing) {
                if dot { Circle().frame(width: 7, height: 7).padding(2) }
            }
            .contentShape(.interaction, Circle().inset(by: -4))
    }
}

struct CampusActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .padding(.horizontal, 17).frame(minHeight: 44)
            .foregroundStyle(CampusPalette.pillInk(scheme))
            .background(CampusPalette.pillFill(scheme), in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.42)
    }
}

struct CampusChip: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var active = false
    var small = false
    var body: some View {
        Text(text).font(.system(size: small ? 10 : 12, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, small ? 7 : 10).padding(.vertical, small ? 3 : 6)
            .foregroundStyle(active ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme))
            .background(active ? CampusPalette.pillFill(scheme) : CampusPalette.tonal(scheme), in: Capsule())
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
        HStack(spacing: 20) {
            ForEach(values, id: \.self) { value in
                let active = selection == value
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { selection = value }
                } label: {
                    Text(title(value)).font(.system(size: 14, weight: active ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.72).padding(.vertical, 10)
                        .foregroundStyle(active ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme))
                        .overlay(alignment: .bottom) {
                            if active { Capsule().frame(height: 2).matchedGeometryEffect(id: "line", in: ns) }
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
        HStack(spacing: 4) {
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
        }.font(.subheadline).padding(.horizontal, 15).frame(height: 40).background { CampusGlass(radius: 20) }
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
        }.font(compact ? .caption.bold() : .subheadline.weight(.semibold))
    }
}
