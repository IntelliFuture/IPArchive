import Foundation

public final class CookieStore: @unchecked Sendable {
    private let fileURL: URL
    private let storage: HTTPCookieStorage

    public init(fileURL: URL? = nil, storage: HTTPCookieStorage = .shared) {
        self.fileURL = fileURL ?? FileManager.default.applicationSupportDirectory.appending(path: "IPAHelper/cookies.plist")
        self.storage = storage
    }

    public func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let properties = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [[HTTPCookiePropertyKey: Any]] else {
            return
        }

        for item in properties {
            if let cookie = HTTPCookie(properties: item) {
                storage.setCookie(cookie)
            }
        }
    }

    public func save() {
        let cookies = storage.cookies ?? []
        let properties = cookies.compactMap(\.properties)

        do {
            let fileManager = FileManager.default
            let directoryURL = fileURL.deletingLastPathComponent()
            try fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)
            let data = try PropertyListSerialization.data(fromPropertyList: properties, format: .xml, options: 0)
            try data.write(to: fileURL, options: .atomic)
            // Atomic writes replace the inode, so permissions must be applied after every save.
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            // Cookie persistence should not fail the active App Store request.
        }
    }
}

extension FileManager {
    var applicationSupportDirectory: URL {
        urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
}
