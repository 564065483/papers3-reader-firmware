import SwiftUI
import SwiftData

@main
struct WarmDiaryApp: App {
    @State private var lock = AppLock()
    @State private var player = AudioPlayer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(lock)
                .environment(player)
                .preferredColorScheme(.light)
                .tint(Theme.cocoa)
                .fontDesign(.rounded)
        }
        .modelContainer(for: [DiaryEntry.self, Attachment.self])
    }
}
