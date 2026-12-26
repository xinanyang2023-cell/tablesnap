import SwiftUI

@main
struct TableSnapApp: App {
    @StateObject private var store = DocumentStore()
    @StateObject private var subscription = SubscriptionManager()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(subscription)
                .tint(Color("AccentColor"))
        }
    }
}
