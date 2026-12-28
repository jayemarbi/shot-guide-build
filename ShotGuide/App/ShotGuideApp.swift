import SwiftUI
import UserNotifications

@main
struct ShotGuideApp: App {
    @StateObject private var store = TripStore()
    @StateObject private var location = LocationService()
    @StateObject private var tagLibrary = TagLibrary()
    @StateObject private var songs = SongLibrary()
    @StateObject private var looks = LookLibrary()
    @StateObject private var packs = PackStore()
    @StateObject private var places = WhereFinder()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared

        WatchLink.shared.start()

        if Tour.page == nil, let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            CameraReport.write(to: documents)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {

                if let page = Tour.page {
                    TourRoot(page: page)
                } else {
                    HomeView()
                }
            }
                .environmentObject(store)
                .environmentObject(location)
                .environmentObject(tagLibrary)
                .environmentObject(songs)
                .environmentObject(looks)
                .environmentObject(packs)
                .environmentObject(places)
                .preferredColorScheme(.dark)
                .tint(.orange)
                .onAppear { location.start() }
        }
    }
}
