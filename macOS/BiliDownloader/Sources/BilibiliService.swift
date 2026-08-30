import CryptoKit
import Foundation

enum BilibiliError: LocalizedError {
    case invalidInput
    case api(String)
    case invalidResponse
    case noMedia

    var errorDescription: String? {
        switch self {
        case .invalidInput: "请输入 BV/AV 号或哔哩哔哩视频链接"
        case .api(let message): message
        case .invalidResponse: "服务器返回了无法识别的数据"
        case .noMedia: "没有找到可下载的音视频流，内容可能需要登录或大会员权限"
        }
    }
}

actor BilibiliService {
    static let shared = BilibiliService()

    private let session: URLSession
    private let decoder = JSONDecoder()
    private var cachedWBI: (key: String, expires: Date)?

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchVideo(from input: String, cookie: String = "") async throws -> VideoInfo {
        let identifier = try await resolveIdentifier(input)
        var components = URLComponents(string: "https://api.bilibili.com/x/web-interface/view")!
        switch identifier {
        case .bvid(let value): components.queryItems = [.init(name: "bvid", value: value)]
        case .aid(let value): components.queryItems = [.init(name: "aid", value: String(value))]
        }
        let envelope: APIEnvelope<VideoInfo> = try await request(components.url!, cookie: cookie)
        guard envelope.code == 0, let data = envelope.data else {
            throw BilibiliError.api(envelope.message ?? "视频信息获取失败")
        }
        return data
    }

    func fetchPlayInfo(bvid: String, cid: Int64, cookie: String = "") async throws -> PlayInfo {
        var params = [
            "bvid": bvid,
            "cid": String(cid),
            "fnval": "4048",
            "fnver": "0",
            "fourk": "1",
            "qn": "127"
        ]
        let signed = try await signedParameters(params, cookie: cookie)
        params.merge(signed) { _, signed in signed }

        var components = URLComponents(string: "https://api.bilibili.com/x/player/wbi/playurl")!
        components.queryItems = params.sorted { $0.key < $1.key }.map(URLQueryItem.init)
        let envelope: APIEnvelope<PlayData> = try await request(components.url!, cookie: cookie)
        guard envelope.code == 0, let data = envelope.data else {
            throw BilibiliError.api(envelope.message ?? "媒体地址获取失败")
        }
        guard let dash = data.dash, !dash.video.isEmpty else { throw BilibiliError.noMedia }

        let names = Dictionary(uniqueKeysWithValues: zip(data.acceptQuality, data.acceptDescription))
        let qualityIDs = Set(dash.video.map(\.id))
        let qualities = qualityIDs.sorted(by: >).map {
            VideoQuality(id: $0, name: names[$0] ?? "清晰度 \($0)")
        }
        return PlayInfo(
            qualities: qualities,
            videoStreams: dash.video.map(\.model),
            audioStreams: (dash.audio ?? []).map(\.model)
        )
    }

    private enum Identifier { case bvid(String), aid(Int64) }

    private func resolveIdentifier(_ rawInput: String) async throws -> Identifier {
        var input = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: input), let host = url.host, host.contains("b23.tv") {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            let (_, response) = try await session.data(for: request)
            if let resolved = response.url?.absoluteString { input = resolved }
        }
        if let range = input.range(of: #"BV[0-9A-Za-z]{10}"#, options: [.regularExpression, .caseInsensitive]) {
            return .bvid(String(input[range]))
        }
        if let range = input.range(of: #"(?:av)?[0-9]{5,}"#, options: [.regularExpression, .caseInsensitive]),
           let aid = Int64(input[range].replacingOccurrences(of: "av", with: "", options: .caseInsensitive)) {
            return .aid(aid)
        }
        throw BilibiliError.invalidInput
    }

    private func signedParameters(_ params: [String: String], cookie: String) async throws -> [String: String] {
        let key = try await wbiKey(cookie: cookie)
        let wts = String(Int(Date().timeIntervalSince1970))
        var values = params
        values["wts"] = wts
        let disallowed = CharacterSet(charactersIn: "!'()*")
        let query = values.sorted { $0.key < $1.key }.map { key, value in
            let filtered = value.unicodeScalars.filter { !disallowed.contains($0) }.map(String.init).joined()
            return "\(key.urlEncoded)=\(filtered.urlEncoded)"
        }.joined(separator: "&")
        let digest = Insecure.MD5.hash(data: Data((query + key).utf8)).map { String(format: "%02x", $0) }.joined()
        return ["wts": wts, "w_rid": digest]
    }

    private func wbiKey(cookie: String) async throws -> String {
        if let cachedWBI, cachedWBI.expires > Date() { return cachedWBI.key }
        let envelope: APIEnvelope<NavData> = try await request(URL(string: "https://api.bilibili.com/x/web-interface/nav")!, cookie: cookie)
        guard let image = envelope.data?.wbiImage,
              let imageKey = image.imageURL.split(separator: "/").last?.split(separator: ".").first,
              let subKey = image.subURL.split(separator: "/").last?.split(separator: ".").first else {
            throw BilibiliError.api("WBI 签名信息获取失败")
        }
        let source = Array(String(imageKey) + String(subKey))
        let table = [46,47,18,2,53,8,23,32,15,50,10,31,58,3,45,35,27,43,5,49,33,9,42,19,29,28,14,39,12,38,41,13,37,48,7,16,24,55,40,61,26,17,0,1,60,51,30,4,22,25,54,21,56,59,6,63,57,62,11,36,20,34,44,52]
        let key = String(table.compactMap { $0 < source.count ? source[$0] : nil }.prefix(32))
        cachedWBI = (key, Date().addingTimeInterval(6 * 3600))
        return key
    }

    private func request<T: Decodable>(_ url: URL, cookie: String) async throws -> APIEnvelope<T> {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        if !cookie.isEmpty { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw BilibiliError.invalidResponse
        }
        return try decoder.decode(APIEnvelope<T>.self, from: data)
    }
}

private struct APIEnvelope<T: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: T?
}

private struct NavData: Decodable {
    let wbiImage: WBIImage?
    enum CodingKeys: String, CodingKey { case wbiImage = "wbi_img" }
}

private struct WBIImage: Decodable {
    let imageURL: String
    let subURL: String
    enum CodingKeys: String, CodingKey {
        case imageURL = "img_url"
        case subURL = "sub_url"
    }
}

private struct PlayData: Decodable {
    let acceptQuality: [Int]
    let acceptDescription: [String]
    let dash: DashData?
    enum CodingKeys: String, CodingKey {
        case acceptQuality = "accept_quality"
        case acceptDescription = "accept_description"
        case dash
    }
}

private struct DashData: Decodable {
    let video: [StreamData]
    let audio: [StreamData]?
}

private struct StreamData: Decodable {
    let id: Int
    let baseURL: URL
    let backupURL: [URL]?
    let codecs: String
    let bandwidth: Int
    let width: Int?
    let height: Int?

    enum CodingKeys: String, CodingKey {
        case id, codecs, bandwidth, width, height
        case baseURL = "baseUrl"
        case backupURL = "backupUrl"
    }

    var model: MediaStream {
        MediaStream(id: id, url: baseURL, backupURLs: backupURL ?? [], codecs: codecs,
                    bandwidth: bandwidth, width: width, height: height)
    }
}

private extension String {
    var urlEncoded: String {
        addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? self
    }
}
