import AppKit
import Foundation
import IPAHelperCore

enum BusyKind: Equatable {
    case auth
    case search
    case download
}

@MainActor
final class IPAHelperModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var authCode = ""
    @Published var account: Account?
    @Published var searchTerm = ""
    @Published var platform: Platform = .iPhone
    @Published var results: [AppStoreApp] = []
    @Published var selectedApp: AppStoreApp?
    @Published var status = "Ready"
    @Published private(set) var busyKind: BusyKind?
    @Published var shouldPurchaseIfNeeded = true
    @Published var activityLog: [String] = ["Ready"]
    @Published var errorMessage: String?
    @Published var needsAuthCode = false
    @Published var hasSearched = false
    @Published var lastDownloadedFileURL: URL?
    @Published var downloadWarning: String?
    @Published private(set) var searchRevision = 0

    private let client = AppStoreClient()
    private let patcher = IPAPatcher()
    private var currentTask: Task<Void, Never>?

    var isBusy: Bool {
        busyKind != nil
    }

    init() {
        do {
            account = try client.savedAccount()
            email = account?.email ?? ""
            if let account {
                status = "Signed in as \(account.email)"
                activityLog = [timestamped(status)]
            }
        } catch {
            setError(error)
        }
    }

    func login() {
        guard !isBusy else { return }
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "Enter your Apple Account email and password."
            return
        }

        run(needsAuthCode ? "Verifying code" : "Contacting Apple", kind: .auth) {
            do {
                let endpoint = try await self.client.bag()
                let account = try await self.client.login(
                    email: self.email,
                    password: self.password,
                    authCode: self.authCode,
                    endpoint: endpoint
                )
                self.account = account
                self.authCode = ""
                self.needsAuthCode = false
                self.setStatus("Signed in as \(account.email)")
            } catch AppStoreClientError.authCodeRequired {
                self.authCode = ""
                self.needsAuthCode = true
                self.setStatus("Verification code required")
            }
        }
    }

    func cancelVerification() {
        authCode = ""
        needsAuthCode = false
        errorMessage = nil
        setStatus("Enter your Apple Account details")
    }

    func signOut() {
        if busyKind != .auth {
            currentTask?.cancel()
        }

        do {
            try client.signOut()
            account = nil
            password = ""
            authCode = ""
            needsAuthCode = false
            hasSearched = false
            lastDownloadedFileURL = nil
            downloadWarning = nil
            results = []
            selectedApp = nil
            setStatus("Signed out.")
        } catch {
            setError(error)
        }
    }

    func search() {
        guard !isBusy else { return }
        guard let account else {
            errorMessage = "Sign in before searching the App Store."
            return
        }
        let term = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            errorMessage = "Enter an app name or keyword."
            return
        }

        run("Searching the App Store", kind: .search) {
            let results = try await self.client.search(term: term, limit: 30, platform: self.platform, account: account)
            try Task.checkCancellation()
            let currentTerm = self.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
            guard currentTerm == term else {
                self.setStatus("Search term changed")
                return
            }
            self.results = results
            self.hasSearched = true
            self.selectedApp = self.results.first
            self.lastDownloadedFileURL = nil
            self.downloadWarning = nil
            self.setStatus(self.results.isEmpty ? "No apps found" : "Found \(self.results.count) apps")
            self.searchRevision += 1
        }
    }

    func downloadSelected() {
        guard !isBusy else { return }
        guard let account, let selectedApp else {
            errorMessage = "Select an app before downloading."
            return
        }

        lastDownloadedFileURL = nil
        downloadWarning = nil
        run("Preparing download for \(selectedApp.name)", kind: .download) {
            do {
                try await self.download(selectedApp, account: account)
            } catch AppStoreClientError.licenseRequired where self.shouldPurchaseIfNeeded {
                self.setStatus("Getting a free license")
                do {
                    try await self.client.purchase(selectedApp, account: account)
                } catch AppStoreClientError.licenseAlreadyExists {
                    self.setStatus("License confirmed")
                }
                try await self.download(selectedApp, account: account)
            }
        }
    }

    func cancelCurrentOperation() {
        guard currentTask != nil else { return }
        setStatus("Cancelling…")
        currentTask?.cancel()
    }

    func selectApp(_ app: AppStoreApp) {
        guard selectedApp?.id != app.id else { return }
        selectedApp = app
        lastDownloadedFileURL = nil
        downloadWarning = nil
        errorMessage = nil
    }

    func clearSelection() {
        guard selectedApp != nil else { return }
        selectedApp = nil
        lastDownloadedFileURL = nil
        downloadWarning = nil
        errorMessage = nil
    }

    func showDownloadedFile() {
        guard let lastDownloadedFileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([lastDownloadedFileURL])
    }

    func clearError() {
        errorMessage = nil
    }

    private func download(_ app: AppStoreApp, account: Account) async throws {
        setStatus("Requesting download from Apple")
        let request = try await client.requestDownload(for: app, account: account)
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let safeName = app.bundleIdentifier.replacingOccurrences(of: "/", with: "_")
        let destination = downloads.appending(path: "\(safeName)_\(app.id).ipa")

        setStatus("Downloading \(app.name)")
        try await client.downloadPackage(from: request.packageURL, to: destination)
        try Task.checkCancellation()
        lastDownloadedFileURL = destination

        do {
            setStatus("Adding App Store metadata")
            try patcher.patch(packageAt: destination, metadata: request.metadata, sinfs: request.sinfs, account: account)
            setStatus("Saved \(app.name) to Downloads")
        } catch {
            downloadWarning = "The IPA was saved without App Store installation metadata (iTunesMetadata.plist and SC_Info sinf). It can be used for archiving and analysis, but cannot be installed directly."
            recordActivity("Metadata warning: \(error.localizedDescription)")
            setStatus("Saved IPA to Downloads")
        }

        recordActivity("File: \(destination.path)")
    }

    private func run(
        _ message: String,
        kind: BusyKind,
        operation: @escaping @MainActor () async throws -> Void
    ) {
        guard !isBusy else { return }

        busyKind = kind
        errorMessage = nil
        setStatus(message)

        currentTask = Task {
            do {
                try await operation()
            } catch {
                if isCancellation(error) {
                    if kind == .auth || account != nil {
                        setStatus("Cancelled")
                    }
                } else if kind == .auth || account != nil {
                    setError(error)
                }
            }
            busyKind = nil
            currentTask = nil
        }
    }

    private func setStatus(_ message: String) {
        status = message
        recordActivity(message)
    }

    private func recordActivity(_ message: String) {
        activityLog.insert(timestamped(message), at: 0)
        if activityLog.count > 30 {
            activityLog.removeLast(activityLog.count - 30)
        }
    }

    private func setError(_ error: Error) {
        let message = userFacingMessage(for: error)
        status = message
        errorMessage = message
        recordActivity("Error: \(message)")
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError {
            return urlError.code == .cancelled
        }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    private func userFacingMessage(for error: Error) -> String {
        let message = error.localizedDescription

        if message.contains("MZFinance.BadLogin.Configurator_message") {
            return "Apple did not accept the sign-in. Check your password, approve the sign-in request, and try the latest verification code."
        }
        if message.contains("plist decode failed for HTTP 404") {
            return "Apple's sign-in session expired before it completed. Start sign-in again and use the newest verification code."
        }

        return message
    }

    private func timestamped(_ message: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return "\(formatter.string(from: Date()))  \(message)"
    }
}
