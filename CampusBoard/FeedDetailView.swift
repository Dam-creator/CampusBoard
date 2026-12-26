import SwiftUI

struct EventLabels:View {
    let event:MapEvent
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            if !event.time.isEmpty { Label(event.time,systemImage:"clock") }
            if !event.location.isEmpty { Label(event.location + (event.location_confidence == "inferred" ? "（推断）" : ""),systemImage:"mappin.and.ellipse") }
        }.font(.footnote.weight(.medium))
    }
}

struct FeedDetailView:View {
    @Environment(\.colorScheme) private var scheme
    let entry:FeedEntry
    @EnvironmentObject private var tasks:TaskStore
    @State private var preview:Photo?
    private struct Photo:Identifiable { let id:URL }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                CampusEyebrow(text:entry.source + "  /  " + (entry.date.map { CampusTime.format($0,"yyyy.MM.dd") } ?? ""))
                Text(entry.title).font(.title2.bold()).lineSpacing(5)
                if !entry.events.isEmpty {
                    VStack(alignment:.leading,spacing:12) {
                        CampusEyebrow(text:"活动时空  /  EVENT")
                        ForEach(entry.events.indices,id:\.self) { i in EventLabels(event:entry.events[i]) }
                    }.glassCard()
                }
                if !entry.images.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(entry.images.indices,id:\.self) { index in
                                let url = entry.images[index]
                                Button { preview = Photo(id:url) } label:{
                                    AsyncImage(url:url) { phase in
                                        if let image = phase.image { image.resizable().scaledToFill().frame(width:176,height:132).clipShape(RoundedRectangle(cornerRadius:16,style:.continuous)) }
                                        else if phase.error == nil { Color.primary.opacity(0.05).frame(width:176,height:132).clipShape(RoundedRectangle(cornerRadius:16,style:.continuous)) }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                Text(entry.body.isEmpty ? (entry.summary.isEmpty ? "请打开原文阅读全文。" : entry.summary) : entry.body)
                    .lineSpacing(6).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(18)
                .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
        }.background { CampusBackdrop() }
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(entry.channel.shortName).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = entry.url { ShareLink(item:url) }
            else { ShareLink(item:entry.title + "\n" + entry.body) }
        }
        .safeAreaInset(edge:.bottom) {
            HStack {
                AddTaskButton { tasks.addFromFeed(entry:entry) }.buttonStyle(CampusActionStyle())
                Spacer()
                if let url = entry.url { Link(destination:url) { Label("打开原文",systemImage:"arrow.up.right").font(.subheadline.bold()) } }
            }.padding(.leading,7).padding(.trailing,18).padding(.vertical,7).background { CampusGlass(radius:29,floating:true) }.padding(.horizontal,14).padding(.bottom,6)
        }
        .fullScreenCover(item:$preview) { photo in
            ZStack(alignment:.topTrailing) {
                Color.black.ignoresSafeArea()
                AsyncImage(url:photo.id) { phase in
                    if let image = phase.image { image.resizable().scaledToFit() }
                    else if phase.error == nil { ProgressView().tint(.white) }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                Button { preview = nil } label:{ CampusRoundIcon(icon:"xmark") }.padding()
            }
        }
    }
}

