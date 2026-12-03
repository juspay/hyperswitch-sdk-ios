//
//  Environment.swift
//  hyperswitch
//
//  Created by Kuntimaddi Manideep on 24/01/25.
//

import Foundation

package enum SDKEnvironment {
    case PROD, SANDBOX

    package static func getEnvironment(_ publishableKey: String) -> SDKEnvironment {
        return publishableKey.contains("_snd_") ? .SANDBOX : .PROD
    }

    static func baseURL(for publishableKey: String) -> String {
        return getEnvironment(publishableKey) == .PROD ? "https://api.hyperswitch.io" : "https://sandbox.hyperswitch.io"
    }

    static func loggingURL(
        for publishableKey: String,
        environment: HyperswitchEnvironment? = nil,
        customEndpoints: CustomEndpointConfiguration? = nil
    ) -> String {
        if let custom = customEndpoints?.loggingURL, !custom.isEmpty {
            return custom
        }
        return "\(baseURL(for: publishableKey, environment: environment))/logs/sdk"
    }

    private static func baseURL(for publishableKey: String, environment: HyperswitchEnvironment?) -> String {
        switch environment {
        case .production?: return "https://api.hyperswitch.io"
        case .sandbox?: return "https://sandbox.hyperswitch.io"
        case .integ?: return "https://integ.hyperswitch.io"
        case nil: return baseURL(for: publishableKey)
        }
    }
}
