import Foundation

public struct IPAPatcher: Sendable {
    public init() {}

    public func patch(packageAt packageURL: URL, metadata: [String: AnySendable], sinfs: [Sinf], account: Account) throws {
        // Swift has no standard ZIP writer. The Go project rewrites the IPA and
        // injects iTunesMetadata.plist plus SC_Info/*.sinf. Keeping this service
        // boundary lets us wire ZIPFoundation or minizip next without touching
        // App Store API code.
        throw AppStoreClientError.requestFailed("IPA patching is not implemented yet.")
    }
}

