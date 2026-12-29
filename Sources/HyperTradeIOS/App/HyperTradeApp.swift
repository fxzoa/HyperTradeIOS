import SwiftUI

@main
struct HyperTradeApp: App {
    @State private var store = TradingStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
                .preferredColorScheme(store.isDarkMode ? .dark : .light)
                .task {
                    store.start(stream: MockMarketStream())
                }
        }
    }
}
