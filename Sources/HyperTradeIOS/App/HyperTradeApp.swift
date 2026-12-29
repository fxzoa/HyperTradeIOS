import SwiftUI

@main
struct HyperTradeApp: App {
    @State private var store = TradingStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
                .preferredColorScheme(.dark)
                .task {
                    store.start(stream: MockMarketStream())
                }
        }
    }
}
