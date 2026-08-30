import Foundation
import SwiftUI

@MainActor
final class VideoLibrary: ObservableObject {
    @Published var input = ""
    @Published private(set) var video: VideoInfo?
    @Published private(set) var playInfo: PlayInfo?
    @Published var selectedPageIDs = Set<Int64>()
    @Published var selectedQualityID: Int?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    @AppStorage("bilibiliCookie") private var cookie = ""

    func resolve() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        playInfo = nil
        defer { isLoading = false }
        do {
            let result = try await BilibiliService.shared.fetchVideo(from: input, cookie: cookie)
            video = result
            selectedPageIDs = Set(result.pages.map(\.cid))
            if let first = result.pages.first { await loadQualities(for: first) }
        } catch {
            video = nil
            errorMessage = error.localizedDescription
        }
    }

    func loadQualities(for page: VideoPage) async {
        guard let video else { return }
        do {
            let result = try await BilibiliService.shared.fetchPlayInfo(bvid: video.bvid, cid: page.cid, cookie: cookie)
            playInfo = result
            if selectedQualityID == nil || !result.qualities.contains(where: { $0.id == selectedQualityID }) {
                selectedQualityID = result.qualities.first?.id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clear() {
        video = nil
        playInfo = nil
        selectedPageIDs.removeAll()
        selectedQualityID = nil
        errorMessage = nil
    }
}
