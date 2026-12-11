//
//  VaultDetails.swift
//  Hyperswitch
//

import Foundation
import HyperswitchShared

/// The vault that keeps the card, from the `vault_details` of your server's payment method
/// session: `vault_type` picks the case and `vault_data` fills it.
public enum VaultDetails {
    /// `vault_type: "hyperswitch"`. `environment` defaults to the one the publishable key belongs to.
    case hyperswitch(sdkAuthorization: String, environment: HyperswitchEnvironment? = nil)
    /// `vault_type: "vgs"`.
    case vgs(vaultId: String, environment: String? = nil, routeId: String? = nil, cname: String? = nil)

    /// The bundle's `VaultDetails` (core/types.ts).
    internal var wire: [String: Any] {
        switch self {
        case .hyperswitch(let sdkAuthorization, let environment):
            var data: [String: Any] = ["sdkAuthorization": sdkAuthorization]
            data["environment"] = environment?.paymentMethodsName
            return ["vaultType": "hyperswitch", "vaultData": data]
        case .vgs(let vaultId, let environment, let routeId, let cname):
            var data: [String: Any] = ["vaultId": vaultId]
            data["environment"] = environment
            data["routeId"] = routeId
            data["cname"] = cname
            return ["vaultType": "vgs", "vaultData": data]
        }
    }
}

/// The authorization is a credential: printing, logging or dumping a `VaultDetails` leaves it out.
extension VaultDetails: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        switch self {
        case .hyperswitch(_, let environment):
            return "VaultDetails.hyperswitch(sdkAuthorization: ***, environment: \(environment.map { "\($0)" } ?? "nil"))"
        case .vgs(let vaultId, let environment, let routeId, let cname):
            return "VaultDetails.vgs(vaultId: \(vaultId), environment: \(environment ?? "nil"), routeId: \(routeId ?? "nil"), cname: \(cname ?? "nil"))"
        }
    }

    public var debugDescription: String { description }

    public var customMirror: Mirror { Mirror(self, children: ["description": description]) }
}

extension HyperswitchEnvironment {
    /// As the bundle spells it.
    internal var paymentMethodsName: String {
        switch self {
        case .production: return "PROD"
        case .sandbox: return "SANDBOX"
        case .integ: return "INTEG"
        }
    }
}
