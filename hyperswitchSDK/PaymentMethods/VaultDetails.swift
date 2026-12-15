//
//  VaultDetails.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 11/12/26.
//

import Foundation
import HyperswitchShared

/// The vault that stores the card. Build it from the `vault_details` of your server's payment
/// method session: `vault_type` selects the case and `vault_data` fills it.
public enum VaultDetails {
    /// `vault_type: "hyperswitch"`. `environment` defaults to the `HyperswitchConfiguration`'s.
    case hyperswitch(sdkAuthorization: String, environment: HyperswitchEnvironment? = nil)
    /// `vault_type: "vgs"`.
    case vgs(vaultId: String, environment: String? = nil, routeId: String? = nil, cname: String? = nil)
}
