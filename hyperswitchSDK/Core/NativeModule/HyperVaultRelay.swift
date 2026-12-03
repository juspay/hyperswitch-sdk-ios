//
//  HyperVaultRelay.swift
//  Hyperswitch
//
//  Created by Pradeep Kumar on 22/10/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared

@objc(HyperVaultRelayShim)
internal protocol HyperVaultRelayShim: NSObjectProtocol {
    @objc(attachImpl:)
    func attach(impl: HyperVaultRelayImpl)
    @objc(surfaceForRootTag:)
    func surface(forRootTag rootTag: NSNumber) -> AnyObject?
}

/// HyperVaultRelay (`src/specs/NativeHyperVaultRelay.ts` in hyperswitch-client-core), on the
/// payments host: a CardWidget's line to the card form it pays with, whose hosted form runs on
/// the Payment Methods host. The widget is found by its root tag, like every payments surface;
/// what passes through (the vault's details down, the token reply up) is not read here.
@objc(HyperVaultRelayImpl)
internal final class HyperVaultRelayImpl: NSObject {

    private weak var shim: HyperVaultRelayShim?

    internal func attach(to shim: HyperVaultRelayShim) {
        shim.attach(impl: self)
        DispatchQueue.main.async {
            self.shim = shim
        }
    }

    @objc(openVaultForm:descriptorJson:)
    internal func openVaultForm(_ rootTag: NSNumber, _ descriptorJson: String) {
        DispatchQueue.main.async {
            (self.owner(forRootTag: rootTag) as? CardWidget)?.openVaultForm(descriptorJson)
        }
    }

    @objc(tokenizeVaultForm:formId:resolve:)
    internal func tokenizeVaultForm(_ rootTag: NSNumber, _ formId: String, _ resolve: @escaping (String) -> Void) {
        DispatchQueue.main.async {
            guard let widget = self.owner(forRootTag: rootTag) as? CardWidget else {
                resolve(CardWidget.refusal("No card form is open for this widget."))
                return
            }
            widget.tokenizeVaultForm(formId, reply: resolve)
        }
    }

    /// Main thread. Root tag → surface object → owner.
    private func owner(forRootTag rootTag: NSNumber) -> AnyObject? {
        guard let surface = shim?.surface(forRootTag: rootTag) else { return nil }
        return SurfaceOwners.owner(of: surface)
    }
}
