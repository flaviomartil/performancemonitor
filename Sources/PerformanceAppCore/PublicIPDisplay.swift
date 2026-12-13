import Foundation

public enum PublicIPStatus: Equatable {
    case off
    case loading
    case value(String)
}

public enum PublicIPDisplay {
    public static func status(enabled: Bool, ip: String?) -> PublicIPStatus {
        guard enabled else { return .off }
        if let ip, !ip.isEmpty {
            return .value(ip)
        }
        return .loading
    }
}
