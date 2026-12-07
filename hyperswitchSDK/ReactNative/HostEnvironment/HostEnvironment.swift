//
//  HostEnvironment.swift
//  HyperswitchReactNative
//
//  Created by Harshit Srivastava on 16/10/26.
//

import Foundation
import HyperswitchShared
internal import React
package import React_RCTAppDelegate

package enum HostEnvironment {

    /// The JavaScript the host of [realm] loads, asked for each time it loads. [anchor] is a class
    /// of the framework that packages the realm's bundle; [otaProvider] is the over-the-air
    /// updater of the payments bundle, once started, and nil for the other realms.
    ///
    /// The Info.plist key `HyperswitchSource` selects a development server (`LocalHosted`), the
    /// app's own copy of the bundle (`LocalBundle`) or, by default, the latest over-the-air update
    /// and otherwise the packaged bundle.
    package static func bundleURL(
        for realm: HostRealm,
        anchor: AnyClass,
        otaProvider: (any HyperswitchOTAProviding)?
    ) -> URL? {
        switch Helper.getInfoPlist("HyperswitchSource") {
        case "LocalHosted":
            return RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: realm.entryFile)
        case "LocalBundle":
            return Bundle.main.url(forResource: realm.bundleName, withExtension: "bundle")
        default:
            return otaProvider?.bundleURL()
                ?? Bundle(for: anchor).url(forResource: realm.bundleName, withExtension: "bundle")
        }
    }

    /// Whether `Hyperswitch(configuration:)` starts over-the-air updates of the payments bundle,
    /// when the app links the Airborne plugin.
    package static let startsOTA = true

    /// Called by `Hyperswitch(configuration:)`: boots the payments host, so the first payment
    /// session does not wait for the bundle to load. An embedder may leave the host to boot with
    /// its first surface instead.
    package static func warmUpPaymentsHost(_ factory: RCTReactNativeFactory) {
        factory.initializeHost()
    }
}
