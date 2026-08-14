import Foundation

public enum Platform: String, CaseIterable, Identifiable, Sendable {
    case iPhone = "iphone"
    case iPad = "ipad"
    case appleTV = "appletv"

    public var id: String { rawValue }

    var searchEntity: String {
        switch self {
        case .iPhone: "software"
        case .iPad: "iPadSoftware"
        case .appleTV: "tvSoftware"
        }
    }
}

public struct Account: Codable, Equatable, Sendable {
    public var email: String
    public var passwordToken: String
    public var directoryServicesIdentifier: String
    public var name: String
    public var storeFront: String
    public var pod: String?

    // Storage compatibility contract: legacy JSON contained a plaintext Apple ID "password".
    // It is intentionally omitted so decoding ignores it and KeychainStore re-encoding erases it.
    private enum CodingKeys: String, CodingKey {
        case email
        case passwordToken
        case directoryServicesIdentifier
        case name
        case storeFront
        case pod
    }

    public init(email: String, passwordToken: String, directoryServicesIdentifier: String, name: String, storeFront: String, pod: String?) {
        self.email = email
        self.passwordToken = passwordToken
        self.directoryServicesIdentifier = directoryServicesIdentifier
        self.name = name
        self.storeFront = storeFront
        self.pod = pod
    }
}

public struct AppStoreApp: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: Int64
    public var bundleIdentifier: String
    public var name: String
    public var sellerName: String
    public var price: Decimal
    public var version: String?
    public var artworkURL: URL?

    enum CodingKeys: String, CodingKey {
        case id = "trackId"
        case bundleIdentifier = "bundleId"
        case name = "trackName"
        case sellerName
        case price
        case version
        case artworkURL = "artworkUrl100"
    }

    public init(id: Int64, bundleIdentifier: String, name: String, sellerName: String, price: Decimal, version: String? = nil, artworkURL: URL? = nil) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.sellerName = sellerName
        self.price = price
        self.version = version
        self.artworkURL = artworkURL
    }
}

public struct Sinf: Equatable, Sendable, Decodable {
    public var id: Int64
    public var data: Data

    enum CodingKeys: String, CodingKey {
        case id
        case data = "sinf"
    }

    public init(id: Int64, data: Data) {
        self.id = id
        self.data = data
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let id = try? container.decode(Int64.self, forKey: .id) {
            self.id = id
        } else if let idText = try? container.decode(String.self, forKey: .id), let id = Int64(idText) {
            self.id = id
        } else {
            self.id = 0
        }

        self.data = (try? container.decode(Data.self, forKey: .data)) ?? Data()
    }
}

public struct AnySendable: @unchecked Sendable {
    public var value: Any

    public init(_ value: Any) {
        self.value = value
    }
}

public struct DownloadRequestResult: Sendable {
    public var packageURL: URL
    public var sinfs: [Sinf]
    public var metadata: [String: AnySendable]
}

public enum AppStoreClientError: LocalizedError, Equatable {
    case authCodeRequired
    case accountDisabled
    case browserSignInRequired
    case passwordTokenExpired
    case licenseRequired
    case licenseAlreadyExists
    case subscriptionRequired
    case temporarilyUnavailable
    case invalidResponse(String)
    case requestFailed(String)

    public var errorDescription: String? {
        switch self {
        case .authCodeRequired:
            "Two-factor authentication code is required."
        case .accountDisabled:
            "The Apple Account is disabled."
        case .browserSignInRequired:
            "This Apple Account requires browser sign-in or account review."
        case .passwordTokenExpired:
            "The App Store session expired. Sign in again."
        case .licenseRequired:
            "A license is required before downloading this app."
        case .licenseAlreadyExists:
            "The account already has a license for this app."
        case .subscriptionRequired:
            "This item requires a subscription."
        case .temporarilyUnavailable:
            "This item is temporarily unavailable."
        case .invalidResponse(let message):
            "Invalid App Store response: \(message)"
        case .requestFailed(let message):
            message
        }
    }
}
