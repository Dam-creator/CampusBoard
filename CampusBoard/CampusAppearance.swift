import SwiftUI

struct CampusHeader<Action: View>: View {
    let title: String
    let eyebrow: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment:.leading,spacing:5) {
                CampusEyebrow(text:eyebrow)
                Text(title).font(.system(size:31,weight:.bold)).minimumScaleFactor(0.8).lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            action()
        }
    }
}

struct CampusRoundIcon: View {
    let icon: String

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .background { CampusGlass(radius: 22, raised: true) }
    }
}

struct CampusActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .frame(minHeight: 46)
            .background(.campusGraphite, in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.20)) }
            .shadow(color: .black.opacity(0.18), radius: 9, y: 4)
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.42)
    }
}

private extension ShapeStyle where Self == LinearGradient {
    static var campusGraphite: Self {
        LinearGradient(colors: [Color(white: 0.27), Color(white: 0.10)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct CampusGlass: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let radius: CGFloat
    var raised = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        let dark = scheme == .dark
        ZStack {
            if reduceTransparency {
                shape.fill(Color(white: dark ? (raised ? 0.24 : 0.16) : (raised ? 1 : 0.94)))
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    LinearGradient(colors: [
                        .white.opacity(dark ? (raised ? 0.16 : 0.06) : (raised ? 0.94 : 0.64)),
                        .white.opacity(dark ? 0.02 : 0.24)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            }
            if !reduceTransparency {
                shape.fill(LinearGradient(colors:[.white.opacity(dark ? 0.09 : 0.40),.clear,.clear],startPoint:.top,endPoint:.bottom))
                shape.inset(by:1).strokeBorder(LinearGradient(colors:[.white.opacity(dark ? 0.1 : 0.7),.black.opacity(0.06),.white.opacity(0.24)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8)
            }
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(dark ? 0.23 : 0.98),
                                        .primary.opacity(dark ? 0.10 : 0.08),
                                        .white.opacity(dark ? 0.08 : 0.72)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .shadow(color: .black.opacity(dark ? 0.25 : 0.08), radius: raised ? 8 : 13, y: raised ? 3 : 6)
        .accessibilityHidden(true)
    }
}

struct CampusBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            LinearGradient(colors: dark ? [Color(white: 0.14), Color(white: 0.06), Color(white: 0.12)]
                                 : [Color(white: 0.90), Color(white: 0.985), Color(white: 0.88)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            if !reduceTransparency {
                RadialGradient(colors:[.white.opacity(dark ? 0.13 : 0.96),.clear],center:UnitPoint(x:0.22,y:0.1),startRadius:12,endRadius:370)
                Canvas { context, size in
                    let width = size.width
                    let height = size.height
                    var lower = Path()
                    lower.move(to:CGPoint(x:-width*0.3,y:height*0.6))
                    lower.addCurve(to:CGPoint(x:width*1.3,y:height*0.55),control1:CGPoint(x:width*0.4,y:height*0.3),control2:CGPoint(x:width*0.7,y:height*1.3))
                    context.stroke(lower,with:.linearGradient(Gradient(colors:[.white.opacity(dark ? 0.08 : 0.65),.black.opacity(dark ? 0.14 : 0.045),.white.opacity(dark ? 0.10 : 0.72)]),startPoint:.zero,endPoint:CGPoint(x:width,y:height)),lineWidth:width*0.18)
                    var ribbon = Path()
                    ribbon.move(to: CGPoint(x: -0.3 * width, y: 0.18 * height))
                    ribbon.addCurve(to: CGPoint(x: 1.25 * width, y: 0.42 * height),
                                    control1: CGPoint(x: 0.14 * width, y: 0.92 * height),
                                    control2: CGPoint(x: 0.84 * width, y: -0.10 * height))
                    context.stroke(ribbon, with: .linearGradient(
                        Gradient(colors: [.white.opacity(dark ? 0.12 : 0.95),
                                          .white.opacity(dark ? 0.02 : 0.34),
                                          .white.opacity(dark ? 0.10 : 0.96)]),
                        startPoint: .zero, endPoint: CGPoint(x: width, y: 0.75 * height)),
                                   lineWidth: width * 0.24)
                    context.stroke(ribbon, with: .color(.white.opacity(dark ? 0.12 : 0.85)), lineWidth: width * 0.018)
                }
                .blur(radius: 10)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CampusEyebrow:View {
    let text:String
    var body:some View {
        Text(text.uppercased()).font(.system(size:10,weight:.bold,design:.monospaced)).tracking(1.2).opacity(0.68)
    }
}

struct CampusObsidianSurface: View {
    var body:some View {
        let shape = RoundedRectangle(cornerRadius:26,style:.continuous)
        ZStack {
            shape.fill(LinearGradient(colors:[Color(white:0.21),Color(white:0.085),Color(white:0.03)],startPoint:.topLeading,endPoint:.bottomTrailing))
            Canvas { ctx,size in
                for i in 0..<12 {
                    let r = CGFloat(i)*8 + 52
                    let rect = CGRect(x:size.width*0.94-r,y:-r*0.76,width:r*2,height:r*2)
                    ctx.stroke(Path(ellipseIn:rect),with:.color(.white.opacity(i % 4 == 0 ? 0.18 : 0.07)),lineWidth:0.55)
                }
            }.clipShape(shape)
            shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.55),.white.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8)
        }.shadow(color:.black.opacity(0.2),radius:13,y:6).accessibilityHidden(true)
    }
}

extension View {
    func obsidian() -> some View {
        padding(20).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white).background { CampusObsidianSurface() }
    }
    func glassCard(_ inset:CGFloat = 15) -> some View {
        padding(inset).frame(maxWidth:.infinity,alignment:.leading).background { CampusGlass(radius:20) }
    }
}

struct CampusChip:View {
    @Environment(\.colorScheme) private var scheme
    let text:String
    var active = false
    var body:some View {
        Text(text).font(.caption.weight(.semibold)).lineLimit(1).padding(.horizontal,10).padding(.vertical,6)
            .foregroundStyle(active ? (scheme == .dark ? Color.black : .white) : Color.primary)
            .background(Color.primary.opacity(active ? 1 : 0.075),in:Capsule())
    }
}

struct CampusSegmentedBar<Value:Hashable>:View {
    let values:[Value]
    @Binding var selection:Value
    let title:(Value)->String
    @Namespace private var ns
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        HStack(spacing:2) {
            ForEach(values,id:\.self) { item in
                let active = item == selection
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration:0.26)) { selection = item }
                } label:{
                    Text(title(item)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth:.infinity,minHeight:36).contentShape(Capsule())
                        .foregroundStyle(active ? (scheme == .dark ? Color.black : .white) : Color.primary)
                        .background { if active { Capsule().fill(Color.primary).matchedGeometryEffect(id:"pill",in:ns) } }
                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            }
        }.padding(4).background { CampusGlass(radius:24,raised:true) }
    }
}

struct CampusSearch:View {
    @Binding var query:String
    let prompt:String
    var body:some View {
        HStack {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt,text:$query).autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty { Button("清除",systemImage:"xmark.circle.fill") { query = "" }.labelStyle(.iconOnly) }
        }.font(.subheadline).padding(.horizontal,15).frame(height:45).background { CampusGlass(radius:23,raised:true) }
    }
}

struct AddTaskButton:View {
    @State private var feedback:String?
    let action:()->Bool
    var body:some View {
        Button { feedback = action() ? "已加入待办" : "已在待办中" } label:{
            Label(feedback ?? "加入待办",systemImage:feedback == nil ? "plus.circle" : "checkmark.circle")
        }.font(.subheadline.weight(.semibold))
    }
}
