import Darwin
import Foundation

public protocol DeviceGUIDProviding: Sendable {
    func guid() throws -> String
}

public struct DeviceGUIDProvider: DeviceGUIDProviding {
    public init() {}

    public func guid() throws -> String {
        if let mac = firstHardwareAddress() {
            return mac.map { String(format: "%02X", $0) }.joined()
        }

        return String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).uppercased()
    }

    private func firstHardwareAddress() -> [UInt8]? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else {
            return nil
        }
        defer { freeifaddrs(interfaces) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }

            guard let address = current.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK) else {
                continue
            }

            let linkAddress = UnsafeRawPointer(address).assumingMemoryBound(to: sockaddr_dl.self)
            let length = Int(linkAddress.pointee.sdl_alen)
            guard length == 6 else {
                continue
            }

            let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data) ?? 0
            let bytesOffset = dataOffset + Int(linkAddress.pointee.sdl_nlen)
            let bytes = UnsafeRawPointer(address).advanced(by: bytesOffset).assumingMemoryBound(to: UInt8.self)
            let result = (0..<length).map { bytes[$0] }

            if result.contains(where: { $0 != 0 }) {
                return result
            }
        }

        return nil
    }
}

