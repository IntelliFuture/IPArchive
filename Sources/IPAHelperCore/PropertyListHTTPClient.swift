import Foundation

public final class PropertyListHTTPClient: @unchecked Sendable {
    private let session: URLSession
    private let cookieStore: CookieStore

    public init(cookieStore: CookieStore = CookieStore()) {
        self.cookieStore = cookieStore

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 120
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        configuration.httpAdditionalHeaders = [
            "User-Agent": AppStoreConstants.defaultUserAgent
        ]

        session = URLSession(configuration: configuration)
        self.cookieStore.load()
    }

    func sendPropertyList<T: Decodable>(_ request: URLRequest, decode type: T.Type) async throws -> HTTPResult<T> {
        let (data, response) = try await session.data(for: request)
        cookieStore.save()

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AppStoreClientError.invalidResponse("missing HTTP response")
        }

        if httpResponse.statusCode == 429 {
            throw AppStoreClientError.requestFailed(
                "Rate limited by Apple (HTTP 429, \(data.count) response bytes)."
            )
        }

        let normalized = normalizePropertyListBody(data)
        let decoded: T
        do {
            decoded = try PropertyListDecoder().decode(T.self, from: normalized)
        } catch {
            throw AppStoreClientError.invalidResponse(
                "plist decode failed for HTTP \(httpResponse.statusCode) " +
                "(\(data.count) response bytes; \(decodingFailureDescription(error)))"
            )
        }
        return HTTPResult(statusCode: httpResponse.statusCode, headers: httpResponse.allHeaderFields, data: decoded)
    }

    func sendJSON<T: Decodable>(_ request: URLRequest, decode type: T.Type) async throws -> HTTPResult<T> {
        let (data, response) = try await session.data(for: request)
        cookieStore.save()

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AppStoreClientError.invalidResponse("missing HTTP response")
        }

        let decoded: T
        do {
            decoded = try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AppStoreClientError.invalidResponse(
                "JSON decode failed for HTTP \(httpResponse.statusCode) " +
                "(\(data.count) response bytes; \(decodingFailureDescription(error)))"
            )
        }
        return HTTPResult(statusCode: httpResponse.statusCode, headers: httpResponse.allHeaderFields, data: decoded)
    }

    public func download(from url: URL, to destination: URL, progress: ((Double) -> Void)? = nil) async throws {
        let (temporaryURL, response) = try await session.download(from: url)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw AppStoreClientError.requestFailed("Download request failed.")
        }

        let fileManager = FileManager.default
        try? fileManager.removeItem(at: destination)
        try fileManager.moveItem(at: temporaryURL, to: destination)
        progress?(1)
    }

    func normalizePropertyListBody(_ data: Data) -> Data {
        guard var text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return data
        }

        if let documentRange = text.range(of: #"<Document\b[^>]*>[\s\S]*</Document>"#, options: [.regularExpression, .caseInsensitive]) {
            text = String(text[documentRange])
            text = text.replacingOccurrences(of: #"<Document\b[^>]*>"#, with: "", options: [.regularExpression, .caseInsensitive])
            text = text.replacingOccurrences(of: "</Document>", with: "", options: [.caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let plistRange = text.range(of: #"<plist\b[^>]*>[\s\S]*</plist>"#, options: [.regularExpression, .caseInsensitive]) {
            text = String(text[plistRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let dictRange = text.range(of: #"<dict\b[^>]*>[\s\S]*</dict>"#, options: [.regularExpression, .caseInsensitive]) {
            text = String(text[dictRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if text.contains("<key>") {
            text = "<dict>\(text)</dict>"
        }

        return Data(text.utf8)
    }

    private func decodingFailureDescription(_ error: Error) -> String {
        let category: String
        let codingPath: [CodingKey]

        switch error {
        case DecodingError.typeMismatch(_, let context):
            category = "type mismatch"
            codingPath = context.codingPath
        case DecodingError.valueNotFound(_, let context):
            category = "value not found"
            codingPath = context.codingPath
        case DecodingError.keyNotFound(let key, let context):
            category = "key not found"
            codingPath = context.codingPath + [key]
        case DecodingError.dataCorrupted(let context):
            category = "data corrupted"
            codingPath = context.codingPath
        default:
            return "decoder error of type \(String(describing: type(of: error)))"
        }

        let path = codingPath.isEmpty
            ? "<root>"
            : codingPath.map(\.stringValue).joined(separator: ".")
        return "\(category) at coding path \(path)"
    }
}

struct HTTPResult<T> {
    var statusCode: Int
    var headers: [AnyHashable: Any]
    var data: T

    func header(_ name: String) -> String? {
        for (key, value) in headers {
            guard String(describing: key).caseInsensitiveCompare(name) == .orderedSame else {
                continue
            }
            return String(describing: value)
        }

        return nil
    }
}

func propertyListRequest(url: URL, method: String, headers: [String: String] = [:], body: [String: Any]? = nil) throws -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = method

    for (key, value) in headers {
        request.setValue(value, forHTTPHeaderField: key)
    }

    if let body {
        request.httpBody = try PropertyListSerialization.data(fromPropertyList: body, format: .xml, options: 0)
    }

    return request
}
