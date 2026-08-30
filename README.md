# BiliDownloader for macOS

这是基于 [Majjcom/BiliDownloader](https://github.com/Majjcom/BiliDownloader) 重构的 macOS 原生客户端。新客户端使用 SwiftUI、URLSession 和 Swift Concurrency，不依赖 Python 或 Qt。

> 当前原生版本覆盖普通视频主链路。旧版 PySide 源码仍保留在 `src/`，方便对照尚未迁移的番剧、弹幕和二维码登录能力。

## 已实现

- 输入视频链接、BV 号、AV 号或 `b23.tv` 短链
- 原生视频信息、UP 主、封面和分P展示
- 多分P选择和可用画质选择
- WBI 签名及 DASH 音视频流解析
- 下载任务队列、取消、失败重试和 Finder 定位
- 自动优先选择兼容 QuickTime 的 AVC 流
- FFmpeg 无损合并音视频
- 自定义保存目录和可选 Cookie

## 环境

- macOS 14 Sonoma 或更高版本
- Swift 6.0 或更高版本（完整开发体验建议安装 Xcode）
- [FFmpeg](https://ffmpeg.org/)：`brew install ffmpeg`

## 开发运行

Swift Package 可以直接用 Xcode 打开：

```bash
open Package.swift
```

也可以从命令行构建：

```bash
swift build
swift run BiliDownloader
```

## 构建 `.app`

```bash
./scripts/build-macos-app.sh
open dist/BiliDownloader.app
```

脚本生成 ad-hoc 签名的 `dist/BiliDownloader.app`。公开分发时仍需使用 Apple Developer ID 签名并公证。

## GitHub Actions 自动构建与发布

仓库包含 `.github/workflows/macos.yml`：

- 推送到 `main`、`codex/**` 或发起 Pull Request 时，自动构建 Apple Silicon 与 Intel 两个版本。
- 每次构建完成后，可在 GitHub 的 **Actions → 对应任务 → Artifacts** 下载压缩包，构建产物保留 14 天。
- 推送 `v` 开头的版本标签时，还会自动创建 GitHub Release，并附带两个架构的应用及 SHA-256 文件。

发布新版本：

```bash
git tag -a v1.0.0 -m "BiliDownloader 1.0.0"
git push origin v1.0.0
```

工作流使用 GitHub 提供的临时 `GITHUB_TOKEN` 创建 Release，不需要配置额外密钥。产物采用 ad-hoc 签名；如需消除其他 Mac 上的 Gatekeeper 提示，需要另行配置 Apple Developer ID 证书和公证凭据。

## 项目结构

```text
Package.swift
.github/workflows/macos.yml          # CI 构建与 Release 发布
macOS/BiliDownloader/
├── Info.plist
└── Sources/
    ├── BiliDownloaderApp.swift  # App 生命周期
    ├── ContentView.swift        # 原生界面
    ├── Models.swift             # 领域模型
    ├── BilibiliService.swift    # API 与 WBI 签名
    ├── VideoLibrary.swift       # 视频解析状态
    └── DownloadManager.swift    # 下载、合并与任务状态
src/                              # 上游 PySide 旧客户端（迁移参照）
```

## 使用说明

应用不会绕过哔哩哔哩的访问控制。部分内容和画质需要在设置中填写当前账号的 Cookie，且账号本身必须拥有对应观看权限。请遵守平台条款和著作权规则，仅下载你有权保存的内容。

本项目沿用上游的 [MIT License](LICENSE)。
