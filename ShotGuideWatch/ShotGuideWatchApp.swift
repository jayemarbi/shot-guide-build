import AppIntents
import SwiftUI



@main
struct ShotGuideWatchApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}


struct ShutterIntent: AppIntent {
    static var title: LocalizedStringResource = "Start or stop the shot"
    static var description = IntentDescription("Presses Shot Guide's record button on your phone.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PhoneLink.shared.shutter()
        return .result()
    }
}

struct ShotGuideShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ShutterIntent(),
                    phrases: ["Start the shot in \(.applicationName)", "Stop the shot in \(.applicationName)"],
                    shortTitle: "Shutter",
                    systemImageName: "record.circle")
    }
}
