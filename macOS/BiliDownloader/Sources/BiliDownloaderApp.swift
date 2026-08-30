import SwiftUI

@main
struct BiliDownloaderApp: App {
    @StateObject private var library = VideoLibrary()
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(downloads)
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1120, height: 720)
        .windowToolbarStyle(.unified(showsTitle: false))

        Settings {
            SettingsView()
                .environmentObject(downloads)
                .frame(width: 540, height: 290)
        }
    }
}
