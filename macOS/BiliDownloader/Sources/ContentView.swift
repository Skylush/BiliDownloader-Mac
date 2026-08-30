import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var library: VideoLibrary
    @EnvironmentObject private var downloads: DownloadManager
    @State private var selection: AppSection? = .discover

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.icon)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 240)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Image(systemName: "shippingbox.fill")
                        .foregroundStyle(.pink)
                    Text("BiliDownloader")
                        .font(.caption.weight(.semibold))
                    Spacer()
                }
                .padding(14)
            }
        } detail: {
            switch selection ?? .discover {
            case .discover: DiscoverView(selection: $selection)
            case .downloads: DownloadsView()
            case .settings: SettingsView()
            }
        }
        .background(.background)
    }
}

private struct DiscoverView: View {
    @EnvironmentObject private var library: VideoLibrary
    @EnvironmentObject private var downloads: DownloadManager
    @Binding var selection: AppSection?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("下载你喜欢的视频")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("粘贴哔哩哔哩链接、BV 号或 AV 号")
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    Image(systemName: "link")
                        .foregroundStyle(.secondary)
                    TextField("https://www.bilibili.com/video/BV…", text: $library.input)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .onSubmit { Task { await library.resolve() } }
                    if !library.input.isEmpty {
                        Button { library.input = ""; library.clear() } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                    }
                    Button {
                        Task { await library.resolve() }
                    } label: {
                        if library.isLoading { ProgressView().controlSize(.small) }
                        else { Text("解析").frame(minWidth: 54) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                    .disabled(library.input.trimmingCharacters(in: .whitespaces).isEmpty || library.isLoading)
                }
                .padding(14)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))

                if let error = library.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                if let video = library.video {
                    VideoResultView(video: video, selection: $selection)
                } else if !library.isLoading {
                    EmptyDiscoverView()
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(34)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct VideoResultView: View {
    @EnvironmentObject private var library: VideoLibrary
    @EnvironmentObject private var downloads: DownloadManager
    let video: VideoInfo
    @Binding var selection: AppSection?

    private var selectedPages: [VideoPage] { video.pages.filter { library.selectedPageIDs.contains($0.cid) } }
    private var selectedQuality: VideoQuality? { library.playInfo?.qualities.first { $0.id == library.selectedQualityID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 18) {
                AsyncImage(url: video.pic) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { ZStack { Color.secondary.opacity(0.12); Image(systemName: "play.rectangle.fill").font(.largeTitle).foregroundStyle(.secondary) } }
                }
                .frame(width: 250, height: 142)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 9) {
                    Text(video.title).font(.title2.bold()).lineLimit(2)
                    Label(video.owner.name, systemImage: "person.crop.circle")
                    HStack {
                        Label(video.duration.durationText, systemImage: "clock")
                        Label("\(video.pages.count) 个分P", systemImage: "rectangle.stack")
                        Text(video.bvid).textSelection(.enabled)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if !video.description.isEmpty {
                        Text(video.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }

            Divider()
            HStack {
                Text("选择分P").font(.headline)
                Spacer()
                Button(library.selectedPageIDs.count == video.pages.count ? "取消全选" : "全选") {
                    library.selectedPageIDs = library.selectedPageIDs.count == video.pages.count ? [] : Set(video.pages.map(\.cid))
                }
                .buttonStyle(.link)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                ForEach(video.pages) { page in
                    Toggle(isOn: Binding(
                        get: { library.selectedPageIDs.contains(page.cid) },
                        set: { enabled in
                            if enabled { library.selectedPageIDs.insert(page.cid) }
                            else { library.selectedPageIDs.remove(page.cid) }
                        }
                    )) {
                        HStack {
                            Text("P\(page.page)").font(.caption.bold()).foregroundStyle(.pink)
                            Text(page.part).lineLimit(1)
                            Spacer()
                            Text(page.duration.durationText).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .padding(10)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
                }
            }

            HStack(spacing: 14) {
                Picker("画质", selection: $library.selectedQualityID) {
                    ForEach(library.playInfo?.qualities ?? []) { quality in
                        Text(quality.name).tag(Optional(quality.id))
                    }
                }
                .frame(width: 220)

                Spacer()
                Text("已选择 \(selectedPages.count) 项").foregroundStyle(.secondary)
                Button {
                    guard let quality = selectedQuality else { return }
                    downloads.enqueue(video: video, pages: selectedPages, quality: quality)
                    selection = .downloads
                } label: {
                    Label("加入下载", systemImage: "arrow.down.circle.fill")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
                .disabled(selectedPages.isEmpty || selectedQuality == nil)
            }
        }
        .padding(20)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.separator.opacity(0.55)))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 3)
    }
}

private struct EmptyDiscoverView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "arrow.up.doc.on.clipboard")
                .font(.system(size: 42)).foregroundStyle(.pink.opacity(0.75))
            Text("从一个视频链接开始").font(.headline)
            Text("支持普通视频和多分P视频；下载内容仅供个人合理使用。")
                .font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 230)
    }
}

private struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("下载任务").font(.largeTitle.bold())
                    Text("共 \(downloads.jobs.count) 个任务").foregroundStyle(.secondary)
                }
                Spacer()
                Button("清理已结束任务") { downloads.removeFinished() }
                    .disabled(!downloads.jobs.contains { [.completed, .failed, .cancelled].contains($0.state) })
            }
            .padding(30)

            if downloads.jobs.isEmpty {
                ContentUnavailableView("还没有下载任务", systemImage: "arrow.down.circle", description: Text("解析视频并选择分P后，任务会出现在这里。"))
                    .frame(maxHeight: .infinity)
            } else {
                List(downloads.jobs) { job in
                    DownloadRow(job: job)
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init(top: 6, leading: 22, bottom: 6, trailing: 22))
                }
                .listStyle(.plain)
            }
        }
    }
}

private struct DownloadRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    let job: DownloadJob

    var body: some View {
        HStack(spacing: 14) {
            AsyncImage(url: job.video.pic) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Color.secondary.opacity(0.15) }
            }
            .frame(width: 112, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(job.displayTitle).font(.headline).lineLimit(1)
                    Spacer()
                    Text(job.state.rawValue).font(.caption.weight(.medium)).foregroundStyle(stateColor)
                }
                ProgressView(value: job.progress).tint(stateColor)
                HStack {
                    Text("\(job.quality.name) · \(job.detail)").lineLimit(1)
                    Spacer()
                    if job.state == .completed {
                        Button("在 Finder 中显示") { downloads.reveal(job) }
                    } else if job.state == .failed || job.state == .cancelled {
                        Button("重试") { downloads.retry(job.id) }
                    } else {
                        Button("取消") { downloads.cancel(job.id) }
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                .buttonStyle(.link)
            }
        }
        .padding(13)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
    }

    private var stateColor: Color {
        switch job.state {
        case .completed: .green
        case .failed: .red
        case .cancelled: .secondary
        default: .pink
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        Form {
            Section("下载") {
                LabeledContent("保存位置") {
                    HStack {
                        Text(downloads.destinationURL.path).lineLimit(1).foregroundStyle(.secondary)
                        Button("选择…", action: chooseDirectory)
                    }
                }
                LabeledContent("音视频合并") {
                    HStack {
                        Image(systemName: ffmpegInstalled ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(ffmpegInstalled ? .green : .orange)
                        Text(ffmpegInstalled ? "FFmpeg 已就绪" : "请运行 brew install ffmpeg")
                    }
                }
            }
            Section("哔哩哔哩账号") {
                SecureField("SESSDATA=…（可选）", text: $downloads.cookie)
                Text("Cookie 仅保存在本机用户偏好中，用于访问你有权限观看的内容。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var ffmpegInstalled: Bool {
        ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"]
            .contains(where: FileManager.default.isExecutableFile)
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = downloads.destinationURL
        if panel.runModal() == .OK, let url = panel.url { downloads.downloadDirectory = url.path }
    }
}
