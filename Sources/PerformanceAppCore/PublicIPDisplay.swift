import Foundation

/// What the public-IP row should say. Without this, a lookup switched off in
/// Settings read "Looking up…" forever.
public enum PublicIPDisplay: Equatable, Sendable {
    case off
    case lookingUp
    case address(String)

    public static func state(lookupEnabled: Bool, address: String?) -> PublicIPDisplay {
        guard lookupEnabled else { return .off }
        guard let address, !address.isEmpty else { return .lookingUp }
        return .address(address)
    }
}
