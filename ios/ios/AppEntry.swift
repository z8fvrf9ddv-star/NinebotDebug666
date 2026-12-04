import SwiftUI

@main
struct NinebotIapApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Ninebot IAP (iOS)")
                .font(.title2.bold())
            Text("IAP 引擎与工程骨架已就绪，等待接入蓝牙传输层。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }
}
