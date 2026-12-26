import Foundation

enum ChannelGroup: String, CaseIterable, Codable {
    case college = "各大学院", official = "学校官方与教务", campus = "学生组织与校园生活"

    var shortLabel: String {
        switch self {
        case .college: "各大学院"
        case .official: "学校官方"
        case .campus: "校园生活"
        }
    }
}

struct Channel: Identifiable, Hashable {
    let accountName: String
    let shortName: String
    let group: ChannelGroup
    let icon: String
    let aliases: String
    private let keywords: String
    var id: String { accountName }

    init(_ name: String, _ short: String, _ group: ChannelGroup, _ icon: String, _ aliases: String = "") {
        accountName = name
        shortName = short
        self.group = group
        self.icon = icon
        self.aliases = aliases
        let terms = [name, short, aliases].joined(separator: " ")
        let initials = terms.applyingTransform(.toLatin, reverse: false)?.split(separator: " ").compactMap(\.first) ?? []
        keywords = (terms + " " + String(initials)).lowercased()
    }

    func matches(_ query: String) -> Bool {
        query.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { keywords.contains(String($0)) }
    }
}

enum ChannelCatalog {
    static let all: [Channel] = [
        .init("北京邮电大学","北邮校讯",.official,"building.columns","北邮 官微 bupt"),
        .init("北邮微教务","微教务",.official,"calendar","教务处"),
        .init("北邮研究生院","研究生院",.official,"graduationcap"),
        .init("北京邮电大学学生处","学生处",.official,"person.2"),
        .init("北邮就业创业","就业创业",.official,"briefcase","招聘"),
        .init("北京邮电大学图书馆","图书馆",.official,"books.vertical","tsg"),
        .init("北邮图管会","图管会",.official,"book"),
        .init("北京邮电大学资助中心","资助中心",.official,"gift"),
        .init("北邮信息与通信工程学院","信通院",.college,"antenna.radiowaves.left.and.right","信通 xt"),
        .init("北邮电子工程学院","电子院",.college,"waveform.path.ecg","电院 dy"),
        .init("北邮计语","计算机院",.college,"desktopcomputer","计算机学院 计院 jy 软件学院"),
        .init("北邮网络空间安全学院","网安院",.college,"lock.shield","网安 wa"),
        .init("北邮人工智能学院","人工智能",.college,"brain","AI 智院"),
        .init("北邮智能工程与自动化学院","智自院",.college,"gearshape.2","智自 zz 自动化 zdh"),
        .init("北邮集成电路学院","集电院",.college,"cpu","集电 微电子"),
        .init("北京邮电大学未来学院","未来学院",.college,"sparkles"),
        .init("北京邮电大学卓越工程师学院","卓工院",.college,"wrench.and.screwdriver"),
        .init("北京邮电大学经济管理学院","经管院",.college,"chart.bar","经管 jg"),
        .init("北邮数学科学学院","数院",.college,"function"),
        .init("北邮物理科学与技术学院","理院",.college,"atom","物院"),
        .init("北邮数媒","数媒院",.college,"camera.aperture","数字媒体与设计艺术学院 数媒 sm"),
        .init("北京邮电大学人文学院","人文院",.college,"character.book.closed"),
        .init("北邮马院","马院",.college,"book.closed","马克思主义学院"),
        .init("北京邮电大学国际学院","国际学院",.college,"globe","国院"),
        .init("BUPT IS YOUTH","国院青年",.college,"globe.asia.australia","国际学院"),
        .init("北京邮电大学玛丽女王海南学院","海南学院",.college,"sun.horizon","海院 hy"),
        .init("北邮光电信息学院","光电院",.college,"lightbulb"),
        .init("北京邮电大学世纪学院","世纪学院",.college,"building.2"),
        .init("北京邮电大学学生会","校学生会",.campus,"person.3"),
        .init("北邮青年","北邮青年",.campus,"paperplane"),
        .init("志愿北邮","志愿北邮",.campus,"heart"),
        .init("北邮学生社团","学生社团",.campus,"theatermasks"),
        .init("北邮足协","北邮足协",.campus,"soccerball"),
        .init("北邮后勤部","后勤部",.campus,"fork.knife"),
        .init("北邮校医院","校医院",.campus,"cross.case"),
        .init("北邮人论坛bbs","北邮人论坛",.campus,"bubble.left.and.bubble.right","BYR"),
        .init("北邮阳光邮子","阳光邮子",.campus,"sun.max")
    ]
    static let byName = Dictionary(uniqueKeysWithValues: all.map { ($0.accountName, $0) })
    static func channel(_ name: String) -> Channel {
        if let known = byName[name] { return known }
        let official = ["处","部","院","教务","馆","学校"].contains(where: name.contains)
        let group: ChannelGroup = name.contains("学院") ? .college : official ? .official : .campus
        return Channel(name,name,group,group == .college ? "graduationcap" : "newspaper")
    }
}
