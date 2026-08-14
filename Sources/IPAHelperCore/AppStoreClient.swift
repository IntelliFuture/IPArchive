import Foundation

public final class AppStoreClient: @unchecked Sendable {
    // Keychain compatibility contract: changing this key would orphan existing login sessions.
    private static let accountKey = "account"

    private let httpClient: PropertyListHTTPClient
    private let keychainStore: KeychainStore
    private let guidProvider: DeviceGUIDProviding

    public init(
        httpClient: PropertyListHTTPClient = PropertyListHTTPClient(),
        keychainStore: KeychainStore = KeychainStore(),
        guidProvider: DeviceGUIDProviding = DeviceGUIDProvider()
    ) {
        self.httpClient = httpClient
        self.keychainStore = keychainStore
        self.guidProvider = guidProvider
    }

    public func savedAccount() throws -> Account? {
        try keychainStore.load(Account.self, forKey: Self.accountKey)
    }

    public func signOut() throws {
        try keychainStore.remove(forKey: Self.accountKey)
    }

    public func bag() async throws -> String {
        let guid = try guidProvider.guid()
        var components = URLComponents(string: AppStoreConstants.privateInitURL)!
        components.queryItems = [URLQueryItem(name: "guid", value: guid)]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue("application/xml", forHTTPHeaderField: "Accept")

        let response = try await httpClient.sendPropertyList(request, decode: BagResponse.self)
        guard response.statusCode == 200 else {
            throw AppStoreClientError.requestFailed("Bag request returned HTTP \(response.statusCode).")
        }

        var endpoint = response.data.authEndpoint ?? response.data.urlBag?.authEndpoint ?? AppStoreConstants.privateAuthURL
        if endpoint.contains("auth.itunes.apple.com") {
            if !endpoint.hasSuffix("/fast") && !endpoint.hasSuffix("/fast/") {
                endpoint += "/fast"
            }
            if !endpoint.hasSuffix("/") {
                endpoint += "/"
            }
        }

        return endpoint
    }

    public func login(email: String, password: String, authCode: String = "", endpoint: String? = nil) async throws -> Account {
        let guid = try guidProvider.guid()
        var redirect: URL?
        var lastResponse: HTTPResult<LoginResponse>?

        for attempt in 1...4 {
            let url = redirect ?? URL(string: endpoint ?? AppStoreConstants.privateAuthURL)!
            let cleanedAuthCode = authCode.replacingOccurrences(of: " ", with: "")
            let body: [String: Any] = [
                "appleId": email,
                "attempt": String(attempt),
                "guid": guid,
                "password": "\(password)\(cleanedAuthCode)",
                "rmp": "0",
                "why": "signIn"
            ]

            var request = try propertyListRequest(url: url, method: "POST", headers: [
                "Content-Type": "application/x-www-form-urlencoded"
            ], body: body)
            request.httpShouldHandleCookies = true

            let response = try await httpClient.sendPropertyList(request, decode: LoginResponse.self)
            lastResponse = response

            if response.statusCode == 302, let location = response.header("Location"), let redirectURL = URL(string: location) {
                redirect = redirectURL
                continue
            }

            if attempt == 1 && response.data.failureType == AppStoreConstants.failureInvalidCredentials {
                continue
            }

            try validateLoginResponse(response, authCode: authCode)

            guard let storeFront = response.header("X-Set-Apple-Store-Front"),
                  let passwordToken = response.data.passwordToken,
                  let directoryServicesID = response.data.directoryServicesID else {
                throw AppStoreClientError.invalidResponse("missing account token, DSID, or storefront")
            }

            let firstName = response.data.account?.address?.firstName ?? ""
            let lastName = response.data.account?.address?.lastName ?? ""
            let account = Account(
                email: response.data.account?.email ?? email,
                passwordToken: passwordToken,
                directoryServicesIdentifier: directoryServicesID,
                name: "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces),
                storeFront: storeFront,
                pod: response.header("pod")
            )

            try keychainStore.save(account, forKey: Self.accountKey)
            return account
        }

        throw AppStoreClientError.invalidResponse(lastResponse.map { "too many login attempts, last HTTP \($0.statusCode)" } ?? "too many login attempts")
    }

    public func search(term: String, limit: Int = 20, platform: Platform = .iPhone, account: Account) async throws -> [AppStoreApp] {
        let country = countryCode(from: account.storeFront)
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "entity", value: platform.searchEntity),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "media", value: "software"),
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "country", value: country)
        ]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let response = try await httpClient.sendJSON(request, decode: SearchResponse.self)
        guard response.statusCode == 200 else {
            throw AppStoreClientError.requestFailed("Search returned HTTP \(response.statusCode).")
        }

        return response.data.results
    }

    public func purchase(_ app: AppStoreApp, account: Account) async throws {
        if app.price > 0 {
            throw AppStoreClientError.requestFailed("Purchasing paid apps is not supported.")
        }

        do {
            try await purchase(app, account: account, pricingParameters: "STDQ")
        } catch AppStoreClientError.temporarilyUnavailable {
            try await purchase(app, account: account, pricingParameters: "GAME")
        }
    }

    public func requestDownload(for app: AppStoreApp, account: Account, externalVersionID: String? = nil) async throws -> DownloadRequestResult {
        let guid = try guidProvider.guid()
        let podPrefix = account.pod.map { "p\($0)-" } ?? ""
        var components = URLComponents(string: "https://\(podPrefix)buy.itunes.apple.com\(AppStoreConstants.privateDownloadProductPath)")!
        components.queryItems = [URLQueryItem(name: "guid", value: guid)]

        var body: [String: Any] = [
            "creditDisplay": "",
            "guid": guid,
            "salableAdamId": app.id
        ]
        if let externalVersionID, !externalVersionID.isEmpty {
            body["externalVersionId"] = externalVersionID
        }

        let request = try propertyListRequest(url: components.url!, method: "POST", headers: [
            "Content-Type": "application/x-apple-plist",
            "Accept": "application/xml",
            "iCloud-DSID": account.directoryServicesIdentifier,
            "X-Dsid": account.directoryServicesIdentifier,
            "X-Token": account.passwordToken
        ], body: body)

        let response = try await httpClient.sendPropertyList(request, decode: DownloadResponse.self)
        try validateDownloadResponse(response.data)

        guard let item = response.data.items.first, let packageURL = item.url else {
            throw AppStoreClientError.invalidResponse("download response did not include an item URL")
        }

        return DownloadRequestResult(
            packageURL: packageURL,
            sinfs: item.sinfs,
            metadata: item.metadata.mapValues { AnySendable($0) }
        )
    }

    public func downloadPackage(from url: URL, to destination: URL) async throws {
        try await httpClient.download(from: url, to: destination)
    }

    private func purchase(_ app: AppStoreApp, account: Account, pricingParameters: String) async throws {
        let guid = try guidProvider.guid()
        let podPrefix = account.pod.map { "p\($0)-" } ?? ""
        let url = URL(string: "https://\(podPrefix)buy.itunes.apple.com/WebObjects/MZFinance.woa/wa/buyProduct")!

        let body: [String: Any] = [
            "appExtVrsId": "0",
            "hasAskedToFulfillPreorder": "true",
            "buyWithoutAuthorization": "true",
            "hasDoneAgeCheck": "true",
            "guid": guid,
            "needDiv": "0",
            "origPage": "Software-\(app.id)",
            "origPageLocation": "Buy",
            "price": "0",
            "pricingParameters": pricingParameters,
            "productType": "C",
            "salableAdamId": app.id
        ]

        let request = try propertyListRequest(url: url, method: "POST", headers: [
            "Content-Type": "application/x-apple-plist",
            "iCloud-DSID": account.directoryServicesIdentifier,
            "X-Dsid": account.directoryServicesIdentifier,
            "X-Apple-Store-Front": account.storeFront,
            "X-Token": account.passwordToken
        ], body: body)

        let response = try await httpClient.sendPropertyList(request, decode: PurchaseResponse.self)
        try validatePurchaseResponse(response)
    }

    private func validateLoginResponse(_ response: HTTPResult<LoginResponse>, authCode: String) throws {
        let data = response.data

        if authCode.isEmpty && data.customerMessage == AppStoreConstants.customerBadLogin {
            throw AppStoreClientError.authCodeRequired
        }
        if data.failureType == nil && data.customerMessage == AppStoreConstants.customerAccountDisabled {
            throw AppStoreClientError.accountDisabled
        }
        if data.failureType == nil && data.customerMessage == AppStoreConstants.customerActionSignInPage {
            throw AppStoreClientError.browserSignInRequired
        }
        if data.customerMessage == AppStoreConstants.customerBadLogin {
            throw AppStoreClientError.requestFailed(AppStoreConstants.customerBadLogin)
        }
        if data.failureType != nil {
            throw AppStoreClientError.requestFailed("Login failed.")
        }
        if response.statusCode != 200 || data.passwordToken == nil || data.directoryServicesID == nil {
            throw AppStoreClientError.invalidResponse("login missing expected fields")
        }
    }

    private func validatePurchaseResponse(_ response: HTTPResult<PurchaseResponse>) throws {
        let data = response.data

        if data.failureType == AppStoreConstants.failureTemporarilyUnavailable {
            throw AppStoreClientError.temporarilyUnavailable
        }
        if data.customerMessage == AppStoreConstants.customerSubscriptionRequired {
            throw AppStoreClientError.subscriptionRequired
        }
        if data.failureType == AppStoreConstants.failurePasswordTokenExpired ||
            data.failureType == AppStoreConstants.failureSignInRequired ||
            data.failureType == AppStoreConstants.failureDeviceVerificationFailed ||
            data.customerMessage == AppStoreConstants.customerPasswordChanged {
            throw AppStoreClientError.passwordTokenExpired
        }
        if data.failureType == AppStoreConstants.failureLicenseAlreadyExists {
            throw AppStoreClientError.licenseAlreadyExists
        }
        if response.statusCode == 500 {
            throw AppStoreClientError.licenseAlreadyExists
        }
        if data.failureType != nil {
            throw AppStoreClientError.requestFailed("Purchase failed.")
        }
        if data.jingleDocType != "purchaseSuccess" || data.status != 0 {
            throw AppStoreClientError.invalidResponse("purchase did not return purchaseSuccess")
        }
    }

    private func validateDownloadResponse(_ data: DownloadResponse) throws {
        if data.failureType == AppStoreConstants.failurePasswordTokenExpired ||
            data.failureType == AppStoreConstants.failureSignInRequired ||
            data.failureType == AppStoreConstants.failureDeviceVerificationFailed ||
            data.failureType == AppStoreConstants.failureLicenseAlreadyExists {
            throw AppStoreClientError.passwordTokenExpired
        }
        if data.failureType == AppStoreConstants.failureLicenseNotFound {
            throw AppStoreClientError.licenseRequired
        }
        if data.failureType != nil {
            throw AppStoreClientError.requestFailed("Download failed.")
        }
    }

    private func countryCode(from storeFront: String) -> String {
        let id = storeFront.split(separator: ",").first.map(String.init) ?? storeFront
        return StorefrontCountry.codes[id] ?? "US"
    }
}

private struct BagResponse: Decodable {
    var urlBag: URLBag?
    var authEndpoint: String?

    enum CodingKeys: String, CodingKey {
        case urlBag
        case authEndpoint = "authenticateAccount"
    }
}

private struct URLBag: Decodable {
    var authEndpoint: String?

    enum CodingKeys: String, CodingKey {
        case authEndpoint = "authenticateAccount"
    }
}

private struct LoginResponse: Decodable {
    var failureType: String?
    var customerMessage: String?
    var account: LoginAccount?
    var directoryServicesID: String?
    var passwordToken: String?

    enum CodingKeys: String, CodingKey {
        case failureType
        case customerMessage
        case account = "accountInfo"
        case directoryServicesID = "dsPersonId"
        case passwordToken
    }
}

private struct LoginAccount: Decodable {
    var email: String?
    var address: LoginAddress?

    enum CodingKeys: String, CodingKey {
        case email = "appleId"
        case address
    }
}

private struct LoginAddress: Decodable {
    var firstName: String?
    var lastName: String?
}

private struct SearchResponse: Decodable {
    var resultCount: Int
    var results: [AppStoreApp]
}

private struct PurchaseResponse: Decodable {
    var failureType: String?
    var customerMessage: String?
    var jingleDocType: String?
    var status: Int?
}

struct DownloadResponse: Decodable {
    var failureType: String?
    var customerMessage: String?
    var items: [DownloadItem]
    var jingleDocType: String?
    var status: Int?

    enum CodingKeys: String, CodingKey {
        case failureType
        case customerMessage
        case items = "songList"
        case jingleDocType
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        failureType = try container.decodeIfPresent(String.self, forKey: .failureType)
        customerMessage = try container.decodeIfPresent(String.self, forKey: .customerMessage)
        items = (try? container.decode([DownloadItem].self, forKey: .items)) ?? []
        jingleDocType = try container.decodeIfPresent(String.self, forKey: .jingleDocType)
        status = try container.decodeIfPresent(Int.self, forKey: .status)
    }
}

struct DownloadItem: Decodable {
    var md5: String?
    var url: URL?
    var sinfs: [Sinf]
    var metadata: [String: Any]

    enum CodingKeys: String, CodingKey {
        case md5
        case url = "URL"
        case sinfs
        case metadata
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        md5 = try container.decodeIfPresent(String.self, forKey: .md5)
        if let urlText = try container.decodeIfPresent(String.self, forKey: .url) {
            url = URL(string: urlText)
        } else {
            url = nil
        }
        sinfs = (try? container.decode([Sinf].self, forKey: .sinfs)) ?? []
        metadata = (try? container.decode(PropertyListDictionary.self, forKey: .metadata).storage) ?? [:]
    }
}

private struct PropertyListDictionary: Decodable {
    var storage: [String: Any]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        storage = try container.decode([String: PropertyListValue].self).mapValues(\.value)
    }
}

private enum PropertyListValue: Decodable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([Any])
    case dictionary([String: Any])

    var value: Any {
        switch self {
        case .string(let value): value
        case .int(let value): value
        case .double(let value): value
        case .bool(let value): value
        case .array(let value): value
        case .dictionary(let value): value
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode([PropertyListValue].self) {
            self = .array(value.map(\.value))
        } else if let value = try? container.decode([String: PropertyListValue].self) {
            self = .dictionary(value.mapValues(\.value))
        } else {
            self = .string("")
        }
    }
}
