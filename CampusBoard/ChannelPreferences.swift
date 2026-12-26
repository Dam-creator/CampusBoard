import Foundation
import Combine

@MainActor
final class ChannelPreferences: ObservableObject {
    @Published private(set) var followedAccounts = Set(UserDefaults.standard.stringArray(forKey:"followedAccounts") ?? []) {
        didSet { UserDefaults.standard.set(Array(followedAccounts), forKey:"followedAccounts") }
    }
    @Published private(set) var primaryCollege = UserDefaults.standard.string(forKey:"primaryCollege") {
        didSet { UserDefaults.standard.set(primaryCollege,forKey:"primaryCollege") }
    }
    var hasExplicitPrimaryCollege: Bool { primaryCollege != nil }

    func toggle(_ channel: Channel) {
        if !followedAccounts.insert(channel.id).inserted {
            followedAccounts.remove(channel.id)
            if primaryCollege == channel.id { primaryCollege = nil }
        }
    }

    func setPrimaryCollege(_ channel: Channel) {
        guard channel.group == .college else { return }
        followedAccounts.insert(channel.id)
        primaryCollege = channel.id
    }

    func choose(_ channel: Channel) {
        guard channel.group == .college else { return }
        if primaryCollege == channel.id {
            primaryCollege = nil
        } else {
            setPrimaryCollege(channel)
        }
    }
}
