import AppKit
import IPAHelperCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: IPAHelperModel
    @FocusState private var focusedField: SignInField?
    @State private var showsActivity = false
    @State private var selection: AppStoreApp.ID?

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if model.account == nil {
                    signInWorkspace
                } else {
                    libraryWorkspace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            statusBar
        }
        .background(Palette.canvas)
        .navigationTitle("IPAHelper")
        .navigationSubtitle(navigationSubtitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let account = model.account {
                    Menu {
                        Text(account.email)
                        Divider()
                        Button("Sign Out", role: .destructive) {
                            model.signOut()
                        }
                        .disabled(model.busyKind == .auth)
                    } label: {
                        Label(account.email, systemImage: "person.crop.circle")
                    }
                    .help("Account")
                }

                Button {
                    showsActivity = true
                } label: {
                    Label("Activity", systemImage: "list.bullet.rectangle")
                }
                .help("Show activity")
                .accessibilityLabel("Show activity")
            }
        }
        .sheet(isPresented: $showsActivity) {
            ActivityLogView(items: model.activityLog)
        }
        .onChange(of: model.needsAuthCode) { _, needsAuthCode in
            if needsAuthCode {
                focusedField = .authCode
            } else if model.account == nil {
                focusedField = .email
            }
        }
        .onChange(of: model.account != nil) { _, isSignedIn in
            selection = model.selectedApp?.id
            focusedField = isSignedIn ? .search : .email
        }
        .onChange(of: model.email) {
            dismissErrorAfterInputChange()
        }
        .onChange(of: model.password) {
            dismissErrorAfterInputChange()
        }
        .onChange(of: model.authCode) {
            dismissErrorAfterInputChange()
        }
        .onChange(of: model.searchTerm) {
            dismissErrorAfterInputChange()
        }
        .onAppear {
            selection = model.selectedApp?.id
            focusedField = model.account == nil ? .email : .search
        }
    }

    private var navigationSubtitle: String {
        if let selectedApp = model.selectedApp {
            return selectedApp.name
        }
        if let account = model.account {
            return account.email
        }
        return "Sign in to archive an App Store app"
    }

    private func dismissErrorAfterInputChange() {
        guard model.errorMessage != nil else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            model.clearError()
        }
    }

    private var signInWorkspace: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 64) {
                    signInHero
                        .frame(minWidth: 380, maxWidth: 460, alignment: .leading)

                    signInCard
                        .frame(minWidth: 380, maxWidth: 420)
                }
                .padding(.horizontal, 48)

                signInCard
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 24)
            }
            .padding(.vertical, 52)
            .frame(maxWidth: .infinity, minHeight: 500)
        }
        .onAppear {
            focusedField = .email
        }
    }

    private var signInHero: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "arrow.down.app.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accentColor)
                .padding(20)
                .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("Bring an App Store app into your local archive.")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("Sign in, find an app your account can access, then save its IPA directly to Downloads.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                FeatureRow(icon: "network", title: "Direct from Apple", detail: "Requests go to Apple's App Store services.")
                FeatureRow(icon: "key.fill", title: "Stored in Keychain", detail: "Account credentials stay in macOS Keychain.")
                FeatureRow(icon: "folder.fill", title: "Saved locally", detail: "Downloaded IPA files go to Downloads.")
            }
        }
    }

    private var signInCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            if model.needsAuthCode {
                verificationFields
            } else {
                credentialFields
            }

            if let errorMessage = model.errorMessage {
                NoticeBanner(
                    icon: "exclamationmark.triangle.fill",
                    title: "Sign-in failed",
                    message: errorMessage,
                    color: .red,
                    onDismiss: model.clearError
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .defaultFocus($focusedField, .email)
        .padding(28)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.separator, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.07), radius: 24, y: 10)
        .animation(.easeInOut(duration: 0.2), value: model.errorMessage)
    }

    private var credentialFields: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Sign in to the App Store")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text("Use your Apple Account password. App-specific passwords are not supported.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Apple Account")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("name@example.com", text: $model.email)
                    .textContentType(.username)
                    .focused($focusedField, equals: .email)
                    .onSubmit { focusedField = .password }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Password")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                SecureField("Enter your password", text: $model.password)
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
            }

            Button {
                model.login()
            } label: {
                HStack {
                    if model.isBusy {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(model.isBusy ? "Signing in…" : "Continue")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isBusy || model.email.isEmpty || model.password.isEmpty)

            Label("Your password is never shown in the activity log.", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var verificationFields: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button {
                model.cancelVerification()
            } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)

            Image(systemName: "checkmark.shield.fill")
                .font(.title)
                .foregroundStyle(.orange)
                .padding(15)
                .background(Color.orange.opacity(0.13), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 7) {
                Text("Approve this sign-in")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text("On a trusted Apple device, choose Allow. Then enter the latest 6-digit verification code.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Verification code")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("000000", text: authCodeBinding)
                    .font(.system(.title2, design: .monospaced, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .focused($focusedField, equals: .authCode)
            }

            Button {
                model.login()
            } label: {
                HStack {
                    if model.isBusy {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(model.isBusy ? "Verifying…" : "Verify and sign in")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isBusy || model.authCode.count != 6)

            Text(model.email)
                .font(.caption.monospaced())
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }

    private var authCodeBinding: Binding<String> {
        Binding(
            get: { model.authCode },
            set: { newValue in
                model.authCode = String(newValue.filter(\.isNumber).prefix(6))
            }
        )
    }

    private var libraryWorkspace: some View {
        NavigationSplitView {
            resultsPane
                .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 420)
        } detail: {
            detailPane
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var resultsPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Search apps", text: $model.searchTerm)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .search)
                        .onSubmit { model.search() }
                        .accessibilityLabel("Search apps")

                    if !model.searchTerm.isEmpty {
                        Button {
                            model.searchTerm = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Platform")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("Platform", selection: $model.platform) {
                        Text("iPhone").tag(Platform.iPhone)
                        Text("iPad").tag(Platform.iPad)
                        Text("Apple TV").tag(Platform.appleTV)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityLabel("Platform")
                    .disabled(model.isBusy)
                }
            }
            .padding(16)

            Divider()

            if model.results.isEmpty {
                ContentUnavailableView {
                    Label(
                        model.hasSearched ? "No apps found" : "Find an app",
                        systemImage: model.hasSearched ? "magnifyingglass" : "square.grid.2x2"
                    )
                } description: {
                    Text(model.hasSearched ? "Try another name, keyword, or platform." : "Search the App Store by name or keyword.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                ScrollViewReader { proxy in
                    List(model.results, selection: $selection) { app in
                        AppResultRow(app: app)
                            .tag(app.id)
                            .id(app.id)
                            .contextMenu {
                                Button("Copy Bundle ID") {
                                    copyToPasteboard(app.bundleIdentifier)
                                }
                                Button("Copy App ID") {
                                    copyToPasteboard(String(app.id))
                                }
                            }
                    }
                    .listStyle(.sidebar)
                    .onChange(of: model.searchRevision, initial: true) {
                        guard let firstID = model.results.first?.id else { return }
                        DispatchQueue.main.async {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo(firstID, anchor: .top)
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: selection) { _, selectedID in
            guard let selectedID else {
                model.clearSelection()
                return
            }
            guard let app = model.results.first(where: { $0.id == selectedID }) else { return }
            model.selectApp(app)
        }
        .onChange(of: model.selectedApp?.id) { _, selectedID in
            selection = selectedID
        }
        .onChange(of: model.platform) {
            let term = model.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
            if model.hasSearched && !term.isEmpty {
                model.search()
            }
        }
    }

    private var detailPane: some View {
        Group {
            if let app = model.selectedApp {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        appIdentity(app)
                        metadataCard(app)
                        downloadCard(app)

                        if let fileURL = model.lastDownloadedFileURL {
                            downloadResult(fileURL: fileURL)
                        }
                    }
                    .frame(maxWidth: 760, alignment: .leading)
                    .padding(32)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .background(Palette.canvas)
            } else {
                ContentUnavailableView {
                    Label("Choose an app", systemImage: "cursorarrow.click.2")
                } description: {
                    Text("Select a search result to review its details and download the IPA.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let errorMessage = model.errorMessage {
                NoticeBanner(
                    icon: "exclamationmark.triangle.fill",
                    title: "Something went wrong",
                    message: errorMessage,
                    color: .red,
                    onDismiss: model.clearError
                )
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.errorMessage)
    }

    private func appIdentity(_ app: AppStoreApp) -> some View {
        HStack(alignment: .center, spacing: 20) {
            AppIcon(url: app.artworkURL, size: 104)

            VStack(alignment: .leading, spacing: 6) {
                Text(app.name)
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text(app.sellerName)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(app.bundleIdentifier)
                    .font(.callout.monospaced())
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }

            Spacer(minLength: 12)
        }
    }

    private func metadataCard(_ app: AppStoreApp) -> some View {
        HStack(spacing: 0) {
            MetadataItem(label: "APP ID", value: String(app.id))
            cardDivider
            MetadataItem(label: "VERSION", value: app.version ?? "Unknown")
            cardDivider
            MetadataItem(
                label: "PRICE",
                value: app.price == 0 ? "Free" : String(describing: app.price),
                badge: app.price > 0 ? "Purchase required" : nil
            )
        }
        .padding(.vertical, 18)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.separator, lineWidth: 1)
        }
    }

    private var cardDivider: some View {
        Divider()
            .frame(height: 36)
    }

    private func downloadCard(_ app: AppStoreApp) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Download this IPA")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text("IPAHelper requests the package from Apple and saves it to your Downloads folder.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle("Get a free license if needed", isOn: $model.shouldPurchaseIfNeeded)
                    .font(.callout.weight(.medium))
                    .disabled(app.price > 0)
                Text(
                    app.price > 0
                        ? "Paid apps must be purchased in the App Store before downloading."
                        : "Only free apps can be added to your account automatically."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack {
                Button {
                    model.downloadSelected()
                } label: {
                    HStack {
                        Image(systemName: "arrow.down.to.line")
                        Text("Download IPA")
                        .lineLimit(1)
                        Spacer()
                        Text("Downloads")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.isBusy)

                if model.isBusy {
                    Button("Cancel", role: .cancel) {
                        model.cancelCurrentOperation()
                    }
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
                }
            }

            if model.isBusy {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(model.status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(model.status)
            }
        }
        .padding(20)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.separator, lineWidth: 1)
        }
    }

    private func downloadResult(fileURL: URL) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.downloadWarning == nil ? "Saved to Downloads" : "IPA saved for archiving")
                        .font(.headline)
                    Text(fileURL.lastPathComponent)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Button("Show in Finder") {
                    model.showDownloadedFile()
                }
            }

            if let warning = model.downloadWarning {
                Label(warning, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
            }
        }
        .padding(18)
        .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.green.opacity(0.28), lineWidth: 1)
        }
    }

    private var statusBar: some View {
        HStack(spacing: 9) {
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Circle()
                    .fill(model.errorMessage == nil ? Color.green : Color.red)
                    .frame(width: 7, height: 7)
            }

            Text(model.errorMessage == nil ? model.status : "Error")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.errorMessage == nil ? model.status : "Error")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func copyToPasteboard(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

private enum SignInField: Hashable {
    case email
    case password
    case authCode
    case search
}

private enum Palette {
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let panel = Color(nsColor: .controlBackgroundColor)
}

private struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.callout.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .padding(7)
                .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(detail)")
    }
}

private struct NoticeBanner: View {
    let icon: String
    let title: String
    let message: String
    let color: Color
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Dismiss")
                .accessibilityLabel("Dismiss \(title)")
            }
        }
        .padding(11)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(color.opacity(0.22), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isStaticText)
    }
}

private struct AppResultRow: View {
    let app: AppStoreApp

    var body: some View {
        HStack(spacing: 11) {
            AppIcon(url: app.artworkURL, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(app.sellerName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(app.bundleIdentifier)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(app.name), \(app.sellerName)")
    }
}

private struct AppIcon: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .interpolation(.high)
            default:
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .fill(Color.accentColor.opacity(0.1))
                    Image(systemName: "app.dashed")
                        .font(size > 60 ? .title : .title3)
                        .foregroundStyle(Color.accentColor.opacity(0.65))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .stroke(.separator, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

private struct MetadataItem: View {
    let label: String
    let value: String
    var badge: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
            HStack(spacing: 6) {
                Text(value)
                    .font(.callout.monospaced().weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if let badge {
                    Label(badge, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .labelStyle(.iconOnly)
                        .help(badge)
                        .accessibilityLabel(badge)
                }
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(badge.map { "\(label) \(value), \($0)" } ?? "\(label) \(value)")
    }
}

private struct ActivityLogView: View {
    @Environment(\.dismiss) private var dismiss
    let items: [String]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Activity")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text("Recent App Store and download events")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Text(item)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
                .padding(20)
            }
            .background(Palette.canvas)
        }
        .frame(width: 620, height: 420)
    }
}
