// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BiliDownloaderMac",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "BiliDownloader", targets: ["BiliDownloader"])
    ],
    targets: [
        .executableTarget(
            name: "BiliDownloader",
            path: "macOS/BiliDownloader/Sources"
        )
    ],
    swiftLanguageModes: [.v5]
)
