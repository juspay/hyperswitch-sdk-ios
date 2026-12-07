//
//  HyperHeadless.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 01/08/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
import UIKit
import WebKit

@objc(HyperHeadlessShim)
internal protocol HyperHeadlessShim: NSObjectProtocol {
    @objc(attachImpl:)
    func attach(impl: HyperHeadlessImpl)
    @objc(viewForRootTag:)
    func view(forRootTag rootTag: NSNumber) -> UIView?
    @objc(surfaceForRootTag:)
    func surface(forRootTag rootTag: NSNumber) -> AnyObject?
}

/// Stateless: every call names the surface it comes from by root tag, and the
/// owner of that surface handles it.
@objc(HyperHeadlessImpl)
internal class HyperHeadlessImpl: NSObject {

    private weak var shim: HyperHeadlessShim?

    internal func attach(to shim: HyperHeadlessShim) {
        shim.attach(impl: self)
        DispatchQueue.main.async {
            self.shim = shim
        }
    }

    @objc(getPaymentSession:paymentIntentData:defaultPaymentMethod:savedPaymentMethods:callback:)
    internal func getPaymentSession(
        _ rootTag: NSNumber,
        _ rnMessage: NSDictionary,
        _ rnMessage2: NSDictionary,
        _ rnMessage3: NSArray,
        _ rnCallback: @escaping ([Any]?) -> Void
    ) {
        DispatchQueue.main.async {
            guard let attempt = self.owner(forRootTag: rootTag) as? HeadlessAttempt else {
                print("HyperHeadless: getPaymentSession has no owner for rootTag \(rootTag)")
                return
            }
            attempt.onPaymentSession(
                defaultMethod: rnMessage,
                lastUsedMethod: rnMessage2,
                allMethods: rnMessage3,
                callback: rnCallback
            )
        }
    }

    @objc(updateWalletSupport:isSupported:)
    internal func updateWalletSupport(_ rootTag: NSNumber, _ isSupported: Bool) {
        DispatchQueue.main.async {
            (self.owner(forRootTag: rootTag) as? WalletSupportCheck)?.onSupport(isSupported)
        }
    }

    @objc(exitHeadless:status:type:code:message:)
    internal func exitHeadless(_ rootTag: NSNumber, _ status: String, _ type: String?, _ code: String?, _ message: String?) {
        DispatchQueue.main.async {
            let payload = PaymentExitPayload(status: status, type: type, code: code, message: message)
            switch self.owner(forRootTag: rootTag) {
            case let attempt as HeadlessAttempt:
                attempt.onExit(payload)
            case let widget as CVCWidget:
                widget.resolveConfirmResult(payload)
            case let launch as WalletLaunch:
                launch.onExit(payload)
            case let check as WalletSupportCheck:
                // Its surface ended without reporting.
                check.onSupport(false)
            default:
                print("HyperHeadless: exitHeadless has no owner for rootTag \(rootTag)")
            }
        }
    }

    /// Main thread. Root tag → surface object → owner.
    private func owner(forRootTag rootTag: NSNumber) -> AnyObject? {
        guard let surface = shim?.surface(forRootTag: rootTag) else { return nil }
        return SurfaceOwners.owner(of: surface)
    }

    internal static func decodePaymentMethodData(_ readableMap: NSDictionary) -> Result<PaymentMethod, PMError> {
        // The bundle sends the billing address as an object; PaymentMethod keeps it as JSON text.
        let map = NSMutableDictionary(dictionary: readableMap)
        if let billing = map["billing"], !(billing is String), JSONSerialization.isValidJSONObject(billing),
            let data = try? JSONSerialization.data(withJSONObject: billing)
        {
            map["billing"] = String(data: data, encoding: .utf8)
        }
        if let jsonData = try? JSONSerialization.data(withJSONObject: map),
            let paymentMethod = try? JSONDecoder().decode(PaymentMethod.self, from: jsonData)
        {
            return .success(paymentMethod)
        } else {
            return .failure(
                PMError(
                    code: readableMap["code"] as? String ?? "01",
                    message: readableMap["message"] as? String ?? "No default type found"
                )
            )
        }
    }
}

// MARK: - HeadlessAttempt

/// Owner of one saved-payment-methods surface. Holds exactly what that surface's
/// replies need: the merchant completion (fired once), the latest JS confirm
/// callback (JS registers a fresh one after every confirm) and at most one
/// pending result handler. Main thread.
internal final class HeadlessAttempt {

    private let sdkAuthorization: () -> String
    private let updating: () -> Bool
    private var onHandler: ((any PaymentSessionHandler) -> Void)?
    private var jsCallback: (([Any]?) -> Void)?
    private var handlerDelivered = false
    private var pendingResult: ((PaymentExitPayload) -> Void)?
    private var refusal: PaymentExitPayload?

    internal init(
        sdkAuthorization: @escaping () -> String,
        onHandler: @escaping (any PaymentSessionHandler) -> Void,
        updating: @escaping () -> Bool = { false }
    ) {
        self.sdkAuthorization = sdkAuthorization
        self.onHandler = onHandler
        self.updating = updating
    }

    internal func onPaymentSession(
        defaultMethod: NSDictionary,
        lastUsedMethod: NSDictionary,
        allMethods: NSArray,
        callback: @escaping ([Any]?) -> Void
    ) {
        jsCallback = callback
        guard !handlerDelivered else { return }
        handlerDelivered = true
        let handler = PaymentSessionHandlerImpl(
            defaultMethod: defaultMethod,
            lastUsedMethod: lastUsedMethod,
            allMethods: allMethods,
            sdkAuthorization: sdkAuthorization,
            updating: updating,
            resolveToken: { [self] paymentToken, cvc, resultHandler in
                DispatchQueue.main.async {
                    self.confirm(paymentToken: paymentToken, cvc: cvc, resultHandler: resultHandler)
                }
            }
        )
        let deliver = onHandler
        onHandler = nil
        deliver?(handler)
    }

    private func confirm(paymentToken: String, cvc: String?, resultHandler: @escaping (PaymentExitPayload) -> Void) {
        if let refusal = refusal {
            resultHandler(refusal)
            return
        }
        guard !updating() else {
            resultHandler(.failed(error: Self.error("UPDATE_IN_PROGRESS", "An intent update is in progress; confirm after it completes")))
            return
        }
        guard pendingResult == nil else {
            resultHandler(.failed(error: Self.error("ALREADY_IN_PROGRESS", "Payment confirmation already in progress for this handler")))
            return
        }
        // A React callback can be invoked once; JS registers a new one after each confirm.
        guard let callback = jsCallback else {
            resultHandler(.failed(error: Self.error("NOT_INITIALISED", "The saved payment methods are not ready to confirm")))
            return
        }
        jsCallback = nil
        pendingResult = resultHandler
        var map: [String: Any] = ["paymentToken": paymentToken, "sdkAuthorization": sdkAuthorization()]
        map["cvc"] = cvc
        callback([map])
    }

    internal func onExit(_ payload: PaymentExitPayload) {
        let handler = pendingResult
        pendingResult = nil
        handler?(payload)
    }

    internal func cancel() {
        let cancelled = PaymentExitPayload.failed(
            error: Self.error("CANCELLED", "The saved payment methods session was replaced or closed")
        )
        jsCallback = nil
        refusal = cancelled
        onExit(cancelled)
    }

    private static func error(_ domain: String, _ message: String) -> NSError {
        .hyperswitch(domain, message)
    }
}

// MARK: - PaymentSessionHandlerImpl

internal final class PaymentSessionHandlerImpl: PaymentSessionHandler {

    private let defaultMethod: NSDictionary
    private let lastUsedMethod: NSDictionary
    private let allMethods: NSArray
    private let sdkAuthorization: () -> String
    private let updating: () -> Bool
    private let resolveToken: (_ paymentToken: String, _ cvc: String?, _ resultHandler: @escaping (PaymentExitPayload) -> Void) -> Void

    init(
        defaultMethod: NSDictionary,
        lastUsedMethod: NSDictionary,
        allMethods: NSArray,
        sdkAuthorization: @escaping () -> String,
        updating: @escaping () -> Bool = { false },
        resolveToken: @escaping (_ paymentToken: String, _ cvc: String?, _ resultHandler: @escaping (PaymentExitPayload) -> Void) -> Void
    ) {
        self.defaultMethod = defaultMethod
        self.lastUsedMethod = lastUsedMethod
        self.allMethods = allMethods
        self.sdkAuthorization = sdkAuthorization
        self.updating = updating
        self.resolveToken = resolveToken
    }

    func getCustomerDefaultSavedPaymentMethodData() -> Result<PaymentMethod, PMError> {
        HyperHeadlessImpl.decodePaymentMethodData(defaultMethod)
    }

    func getCustomerLastUsedPaymentMethodData() -> Result<PaymentMethod, PMError> {
        HyperHeadlessImpl.decodePaymentMethodData(lastUsedMethod)
    }

    func getCustomerSavedPaymentMethodData() -> Result<[PaymentMethod], PMError> {
        var methods = [PaymentMethod]()
        for i in 0..<allMethods.count {
            if let map = allMethods[i] as? NSDictionary,
                case .success(let method) = HyperHeadlessImpl.decodePaymentMethodData(map)
            {
                methods.append(method)
            }
        }
        if methods.isEmpty {
            return .failure(PMError(code: "01", message: "No default type found"))
        }
        return .success(methods)
    }

    func confirmWithCustomerDefaultPaymentMethod(cvc: String?, resultHandler: @escaping (PaymentResult) -> Void) {
        confirm(token: defaultMethod["payment_token"] as? String, cvc: cvc, resultHandler: { resultHandler($0.result) })
    }

    func confirmWithCustomerLastUsedPaymentMethod(cvc: String?, resultHandler: @escaping (PaymentResult) -> Void) {
        confirm(token: lastUsedMethod["payment_token"] as? String, cvc: cvc, resultHandler: { resultHandler($0.result) })
    }

    func confirmWithCustomerPaymentToken(paymentToken: String, cvc: String?, resultHandler: @escaping (PaymentResult) -> Void) {
        resolveToken(paymentToken, cvc, { resultHandler($0.result) })
    }

    func confirmWithCustomerDefaultPaymentMethod(cvcWidget: CVCWidget, resultHandler: @escaping (PaymentResult) -> Void) {
        confirm(widget: cvcWidget, token: defaultMethod["payment_token"] as? String, resultHandler: { resultHandler($0.result) })
    }

    func confirmWithCustomerLastUsedPaymentMethod(cvcWidget: CVCWidget, resultHandler: @escaping (PaymentResult) -> Void) {
        confirm(widget: cvcWidget, token: lastUsedMethod["payment_token"] as? String, resultHandler: { resultHandler($0.result) })
    }

    // MARK: pass through: the bundle's raw result out

    func confirmWithCustomerDefaultPaymentMethod(cvc: String? = nil, rawResultHandler: @escaping (PaymentExitPayload) -> Void) {
        confirm(token: defaultMethod["payment_token"] as? String, cvc: cvc, resultHandler: rawResultHandler)
    }

    func confirmWithCustomerLastUsedPaymentMethod(cvc: String? = nil, rawResultHandler: @escaping (PaymentExitPayload) -> Void) {
        confirm(token: lastUsedMethod["payment_token"] as? String, cvc: cvc, resultHandler: rawResultHandler)
    }

    func confirmWithCustomerPaymentToken(paymentToken: String, cvc: String? = nil, rawResultHandler: @escaping (PaymentExitPayload) -> Void)
    {
        resolveToken(paymentToken, cvc, rawResultHandler)
    }

    func confirmWithCustomerDefaultPaymentMethod(cvcWidget: CVCWidget, rawResultHandler: @escaping (PaymentExitPayload) -> Void) {
        confirm(widget: cvcWidget, token: defaultMethod["payment_token"] as? String, resultHandler: rawResultHandler)
    }

    func confirmWithCustomerLastUsedPaymentMethod(cvcWidget: CVCWidget, rawResultHandler: @escaping (PaymentExitPayload) -> Void) {
        confirm(widget: cvcWidget, token: lastUsedMethod["payment_token"] as? String, resultHandler: rawResultHandler)
    }

    private func confirm(token: String?, cvc: String?, resultHandler: @escaping (PaymentExitPayload) -> Void) {
        guard let token = token else {
            resultHandler(.failed(error: Self.noTokenError))
            return
        }
        resolveToken(token, cvc, resultHandler)
    }

    private func confirm(widget: CVCWidget, token: String?, resultHandler: @escaping (PaymentExitPayload) -> Void) {
        guard let token = token else {
            resultHandler(.failed(error: Self.noTokenError))
            return
        }
        guard !updating() else {
            resultHandler(
                .failed(
                    error: NSError.hyperswitch(
                        "UPDATE_IN_PROGRESS",
                        "An intent update is in progress; confirm after it completes"
                    )
                )
            )
            return
        }
        let sdkAuthorization = sdkAuthorization()
        DispatchQueue.main.async {
            widget.confirm(sdkAuthorization: sdkAuthorization, paymentToken: token, resultHandler: resultHandler)
        }
    }

    private static let noTokenError = NSError.hyperswitch(
        "NO_PAYMENT_TOKEN",
        "The selected payment method has no payment token."
    )
}
