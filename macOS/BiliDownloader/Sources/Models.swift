import Foundation

struct VideoInfo: Codable, Sendable, Identifiable, Equatable {
    let bvid: String
    let aid: Int64
    let title: String
    let pic: URL?
    let description: String
    let duration: Int
    let owner: Owner
    let pages: [VideoPage]

    var id: String { bvid }

    enum CodingKeys: String, CodingKey {
        case bvid, aid, title, pic, duration, owner, pages
        case description = "desc"
    }
}

struct Owner: Codable, Sendable, Equatable {
    let name: String
    let face: URL?
}

struct VideoPage: Codable, Sendable, Identifiable, Equatable {
    let cid: Int64
    let page: Int
    let part: String
    let duration: Int

    var id: Int64 { cid }
}

struct PlayInfo: Sendable {
    let qualities: [VideoQuality]
    let videoStreams: [MediaStream]
    let audioStreams: [MediaStream]
}

struct VideoQuality: Sendable, Identifiable, Hashable {
    let id: Int
    let name: String
}

struct MediaStream: Sendable, Hashable {
    let id: Int
    let url: URL
    let backupURLs: [URL]
    let codecs: String
    let bandwidth: Int
    let width: Int?
    let height: Int?
}

enum DownloadState: String, Sendable {
    case waiting = "等待中"
    case preparing = "正在获取媒体信息"
    case downloading = "正在下载"
    case merging = "正在合并"
    case completed = "已完成"
    case failed = "失败"
    case cancelled = "已取消"
}

struct DownloadJob: Identifiable, Sendable {
    let id: UUID
    let video: VideoInfo
    let page: VideoPage
    let quality: VideoQuality
    var progress: Double
    var state: DownloadState
    var detail: String
    var outputURL: URL?

    var displayTitle: String {
        video.pages.count > 1 ? "\(video.title) - P\(page.page) \(page.part)" : video.title
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case discover = "解析视频"
    case downloads = "下载任务"
    case settings = "设置"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .discover: "sparkle.magnifyingglass"
        case .downloads: "arrow.down.circle"
        case .settings: "gearshape"
        }
    }
}

extension Int {
    var durationText: String {
        let hours = self / 3600
        let minutes = (self % 3600) / 60
        let seconds = self % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}

extension String {
    var safeFilename: String {
        let forbidden = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = components(separatedBy: forbidden).joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(cleaned.prefix(160)).isEmpty ? "BiliDownloader" : String(cleaned.prefix(160))
    }
}
