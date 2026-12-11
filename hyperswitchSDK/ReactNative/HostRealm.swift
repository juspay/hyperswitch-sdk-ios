//
//  HostRealm.swift
//  HyperswitchReactNative
//
//  Created by Harshit Srivastava on 16/10/26.
//

import Foundation

/// The SDK's React hosts. Each is a separate JavaScript realm that runs its own bundle.
package enum HostRealm {
    case payments
    case paymentMethods
    case paymentMethodManagement

    /// The bundle's entry file, as a development server serves it.
    package var entryFile: String {
        switch self {
        case .payments: return "index.payments"
        case .paymentMethods: return "index.pm"
        case .paymentMethodManagement: return "index.pmm"
        }
    }

    /// The packaged bundle is `<bundleName>.bundle`.
    package var bundleName: String {
        switch self {
        case .payments: return "hyperswitch.payments"
        case .paymentMethods: return "hyperswitch.pm"
        case .paymentMethodManagement: return "hyperswitch.pmm"
        }
    }
}
