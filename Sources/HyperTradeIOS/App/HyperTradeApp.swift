import SwiftUI

@main
struct HyperTradeApp: App {
    @State private var store = TradingStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
                .preferredColorScheme(store.isDarkMode ? .dark : .light)
                .task {
                    store.start(stream: MockMarketStream())
                }
                .onChange(of: scenePhase) { _, phase in
                    store.setSceneActive(phase == .active)
                }
        }
    }
}
