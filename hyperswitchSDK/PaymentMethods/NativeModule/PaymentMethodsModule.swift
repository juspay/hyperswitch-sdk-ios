//
//  PaymentMethodsModule.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
internal import React

/// The contract with the Payment Methods bundle (`hosted/protocol.ts`). A form or a field is
/// named by its root tag, and a request is a change to its props that names a new `attempt`.
internal enum PaymentMethodsProtocol {
    static let version = 2

    static let formComponent = "HyperPaymentMethodsForm"
    static let fieldComponent = "HyperPaymentMethodsField"

    static let formType = "paymentMethodsForm"
    static let fieldType = "paymentMethodsField"

    enum FieldEvent {
        static let ready = "PM_FIELD_READY"
        static let change = "PM_FIELD_CHANGE"
        static let focus = "PM_FIELD_FOCUS"
        static let blur = "PM_FIELD_BLUR"
        static let layout = "PM_LAYOUT"
        static let error = "PM_FIELD_ERROR"
    }

    enum FormEvent {
        static let ready = "PM_FORM_READY"
        static let change = "PM_FORM_CHANGE"
        static let error = "PM_FORM_ERROR"
        static let tokenizeResult = "PM_TOKENIZE_RESULT"
    }
}

/// Receives what the bundle says about a Payment Methods root.
internal protocol PaymentMethodsEventTarget: AnyObject {
    func paymentMethodsEvent(_ name: String, payload: [String: Any])
}

@objc(PaymentMethodsModuleShim)
internal protocol PaymentMethodsModuleShim: NSObjectProtocol {
    @objc(attachImpl:)
    func attach(impl: PaymentMethodsModuleImpl)
    @objc(surfaceForRootTag:)
    func surface(forRootTag rootTag: NSNumber) -> AnyObject?
}

@objc(PaymentMethodsModuleImpl)
internal final class PaymentMethodsModuleImpl: NSObject {

    private weak var shim: PaymentMethodsModuleShim?

    internal func attach(to shim: PaymentMethodsModuleShim) {
        shim.attach(impl: self)
        onMain { self.shim = shim }
    }

    @objc(emitFieldEvent:eventName:payload:)
    internal func emitFieldEvent(_ rootTag: NSNumber, _ eventName: String, _ payload: NSDictionary) {
        deliver(rootTag, eventName, payload)
    }

    @objc(emitFormEvent:eventName:payload:)
    internal func emitFormEvent(_ rootTag: NSNumber, _ eventName: String, _ payload: NSDictionary) {
        deliver(rootTag, eventName, payload)
    }

    /// Finds the event's form or field through its surface's owner.
    private func deliver(_ rootTag: NSNumber, _ eventName: String, _ payload: NSDictionary) {
        let map = (payload as? [String: Any]) ?? [:]
        onMain {
            guard let surface = self.shim?.surface(forRootTag: rootTag),
                let target = SurfaceOwners.owner(of: surface) as? PaymentMethodsEventTarget
            else { return }
            target.paymentMethodsEvent(eventName, payload: map)
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}
