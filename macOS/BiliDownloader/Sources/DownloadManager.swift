import AppKit
import Foundation
import SwiftUI

@MainActor
final class DownloadManager: ObservableObject {
    @Published private(set) var jobs: [DownloadJob] = []
    @AppStorage("downloadDirectory") var downloadDirectory = ""
    @AppStorage("bilibiliCookie") var cookie = ""

    private var runningTasks: [UUID: Task<Void, Never>] = [:]

    var destinationURL: URL {
        if !downloadDirectory.isEmpty { return URL(fileURLWithPath: downloadDirectory, isDirectory: true) }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
    }

    func enqueue(video: VideoInfo, pages: [VideoPage], quality: VideoQuality) {
        for page in pages where !jobs.contains(where: { $0.video.bvid == video.bvid && $0.page.cid == page.cid && $0.state != .failed && $0.state != .cancelled }) {
            let job = DownloadJob(id: UUID(), video: video, page: page, quality: quality,
                                  progress: 0, state: .waiting, detail: "等待开始", outputURL: nil)
            jobs.insert(job, at: 0)
            runningTasks[job.id] = Task { [weak self] in
                await self?.run(jobID: job.id)
            }
        }
    }

    func cancel(_ id: UUID) {
        runningTasks[id]?.cancel()
        runningTasks[id] = nil
        update(id) {
            $0.state = .cancelled
            $0.detail = "任务已取消"
        }
    }

    func retry(_ id: UUID) {
        update(id) {
            $0.state = .waiting
            $0.progress = 0
            $0.detail = "等待重试"
        }
        runningTasks[id] = Task { [weak self] in await self?.run(jobID: id) }
    }

    func removeFinished() {
        jobs.removeAll { $0.state == .completed || $0.state == .failed || $0.state == .cancelled }
    }

    func reveal(_ job: DownloadJob) {
        if let url = job.outputURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    private func run(jobID: UUID) async {
        guard let job = jobs.first(where: { $0.id == jobID }) else { return }
        update(jobID) { $0.state = .preparing; $0.detail = "正在选择最佳媒体流"; $0.progress = 0.03 }

        do {
            let playInfo = try await BilibiliService.shared.fetchPlayInfo(
                bvid: job.video.bvid, cid: job.page.cid, cookie: cookie
            )
            try Task.checkCancellation()
            let candidates = playInfo.videoStreams.filter { $0.id == job.quality.id }
            let video = (candidates.isEmpty ? playInfo.videoStreams : candidates)
                .sorted { codecScore($0.codecs) == codecScore($1.codecs) ? $0.bandwidth > $1.bandwidth : codecScore($0.codecs) < codecScore($1.codecs) }
                .first
            guard let video else { throw BilibiliError.noMedia }
            let audio = playInfo.audioStreams.max(by: { $0.bandwidth < $1.bandwidth })

            let fileManager = FileManager.default
            try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
            let temp = fileManager.temporaryDirectory.appendingPathComponent("BiliDownloader-\(jobID.uuidString)", isDirectory: true)
            try? fileManager.removeItem(at: temp)
            try fileManager.createDirectory(at: temp, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: temp) }

            update(jobID) { $0.state = .downloading; $0.detail = "正在下载视频"; $0.progress = 0.08 }
            let videoFile = temp.appendingPathComponent("video.m4s")
            try await download(video.url, to: videoFile)
            try Task.checkCancellation()
            update(jobID) { $0.progress = audio == nil ? 0.84 : 0.48 }

            let baseName = job.displayTitle.safeFilename
            let output = availableOutputURL(named: baseName)
            if let audio {
                update(jobID) { $0.detail = "正在下载音频" }
                let audioFile = temp.appendingPathComponent("audio.m4s")
                try await download(audio.url, to: audioFile)
                try Task.checkCancellation()
                update(jobID) { $0.state = .merging; $0.detail = "正在使用 FFmpeg 无损合并"; $0.progress = 0.88 }
                try await merge(video: videoFile, audio: audioFile, output: output)
            } else {
                try fileManager.moveItem(at: videoFile, to: output)
            }
            update(jobID) {
                $0.state = .completed
                $0.detail = "已保存到 \(output.deletingLastPathComponent().path)"
                $0.progress = 1
                $0.outputURL = output
            }
        } catch is CancellationError {
            update(jobID) { $0.state = .cancelled; $0.detail = "任务已取消" }
        } catch {
            update(jobID) { $0.state = .failed; $0.detail = error.localizedDescription }
        }
        runningTasks[jobID] = nil
    }

    private func download(_ url: URL, to destination: URL) async throws {
        var request = URLRequest(url: url)
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        if !cookie.isEmpty { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let (temporaryURL, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw BilibiliError.api("媒体文件下载失败")
        }
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
    }

    private func merge(video: URL, audio: URL, output: URL) async throws {
        guard let ffmpeg = ffmpegURL else {
            throw BilibiliError.api("未找到 FFmpeg。请先运行 brew install ffmpeg，或在设置中查看安装说明。")
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = ffmpeg
            process.arguments = ["-y", "-i", video.path, "-i", audio.path, "-c", "copy", output.path]
            process.standardOutput = FileHandle.nullDevice
            let errorPipe = Pipe()
            process.standardError = errorPipe
            process.terminationHandler = { process in
                if process.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    let message = String(data: data, encoding: .utf8)?.split(separator: "\n").suffix(2).joined(separator: "\n")
                    continuation.resume(throwing: BilibiliError.api(message ?? "FFmpeg 合并失败"))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    private var ffmpegURL: URL? {
        ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"]
            .first(where: { FileManager.default.isExecutableFile(atPath: $0) })
            .map(URL.init(fileURLWithPath:))
    }

    private func codecScore(_ codec: String) -> Int {
        let value = codec.lowercased()
        if value.contains("avc") { return 0 } // 最佳系统兼容性
        if value.contains("hev") || value.contains("hvc") { return 1 }
        return 2
    }

    private func availableOutputURL(named name: String) -> URL {
        let fileManager = FileManager.default
        var candidate = destinationURL.appendingPathComponent(name).appendingPathExtension("mp4")
        var suffix = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = destinationURL.appendingPathComponent("\(name) \(suffix)").appendingPathExtension("mp4")
            suffix += 1
        }
        return candidate
    }

    private func update(_ id: UUID, mutation: (inout DownloadJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        mutation(&jobs[index])
    }
}
