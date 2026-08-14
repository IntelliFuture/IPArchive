import Foundation
@testable import IPAHelperCore
import XCTest

final class IPAHelperCoreTests: XCTestCase {
    func testNormalizesWrappedApplePlistResponse() throws {
        let client = PropertyListHTTPClient(cookieStore: CookieStore(fileURL: temporaryCookieURL()))
        let body = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Document xmlns="http://www.apple.com/itms/">
          <Protocol>
            <plist version="1.0">
              <dict>
                <key>authenticateAccount</key>
                <string>https://auth.itunes.apple.com/auth/v1/native/fast/</string>
              </dict>
            </plist>
          </Protocol>
        </Document>
        """

        let normalized = client.normalizePropertyListBody(Data(body.utf8))
        let plist = try PropertyListSerialization.propertyList(from: normalized, options: [], format: nil)
        let dictionary = try XCTUnwrap(plist as? [String: String])

        XCTAssertEqual(dictionary["authenticateAccount"], "https://auth.itunes.apple.com/auth/v1/native/fast/")
    }

    func testSearchAppDecodesITunesLookupShape() throws {
        let json = """
        {
          "trackId": 123,
          "bundleId": "com.example.app",
          "trackName": "Example",
          "sellerName": "Example Inc.",
          "price": 0,
          "version": "1.2.3",
          "artworkUrl100": "https://example.com/icon.png"
        }
        """

        let app = try JSONDecoder().decode(AppStoreApp.self, from: Data(json.utf8))

        XCTAssertEqual(app.id, 123)
        XCTAssertEqual(app.bundleIdentifier, "com.example.app")
        XCTAssertEqual(app.name, "Example")
        XCTAssertEqual(app.price, 0)
    }

    func testDeviceGuidLooksLikeAppleGuid() throws {
        let guid = try DeviceGUIDProvider().guid()

        XCTAssertEqual(guid.count, 12)
        XCTAssertTrue(guid.allSatisfy { $0.isHexDigit })
    }

    func testDownloadResponseDecodesPurchaseSuccessShape() throws {
        let plist = """
        <?xml version="1.0" encoding="UTF-8" standalone="no"?>
        <plist version="1.0">
          <dict>
            <key>jingleDocType</key><string>purchaseSuccess</string>
            <key>status</key><integer>0</integer>
            <key>authorized</key><false/>
            <key>download-queue-item-count</key><integer>1</integer>
            <key>songList</key>
            <array>
              <dict>
                <key>songId</key><integer>557545298</integer>
                <key>URL</key><string>https://iosapps.itunes.apple.com/itunes-assets/Purple/test.ipa</string>
                <key>sinfs</key>
                <array>
                  <dict>
                    <key>id</key><integer>557545298</integer>
                    <key>sinf</key><data>AQID</data>
                  </dict>
                </array>
              </dict>
            </array>
          </dict>
        </plist>
        """

        let response = try PropertyListDecoder().decode(DownloadResponse.self, from: Data(plist.utf8))

        XCTAssertEqual(response.jingleDocType, "purchaseSuccess")
        XCTAssertEqual(response.status, 0)
        XCTAssertEqual(response.items.first?.url?.absoluteString, "https://iosapps.itunes.apple.com/itunes-assets/Purple/test.ipa")
        XCTAssertEqual(response.items.first?.sinfs.first?.id, 557545298)
    }

    private func temporaryCookieURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appendingPathExtension("plist")
    }
}
