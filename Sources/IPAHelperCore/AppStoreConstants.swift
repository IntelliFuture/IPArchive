import Foundation

enum AppStoreConstants {
    static let defaultUserAgent = "Configurator/2.17 (Macintosh; OS X 15.2; 24C5089c) AppleWebKit/0620.1.16.11.6"

    static let privateInitURL = "https://init.itunes.apple.com/bag.xml"
    static let privateAuthURL = "https://auth.itunes.apple.com/auth/v1/native/fast/"
    static let privateDownloadProductPath = "/WebObjects/MZFinance.woa/wa/volumeStoreDownloadProduct"

    static let failureInvalidCredentials = "-5000"
    static let failurePasswordTokenExpired = "2034"
    static let failureSignInRequired = "2042"
    static let failureLicenseNotFound = "9610"
    static let failureTemporarilyUnavailable = "2059"
    static let failureLicenseAlreadyExists = "5002"
    static let failureDeviceVerificationFailed = "1008"

    static let customerBadLogin = "MZFinance.BadLogin.Configurator_message"
    static let customerAccountDisabled = "Your account is disabled."
    static let customerSubscriptionRequired = "Subscription Required"
    static let customerPasswordChanged = "Your password has changed."
    static let customerActionSignInPage = "AMD-Action::SP"
}

