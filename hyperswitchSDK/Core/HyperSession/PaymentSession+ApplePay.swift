//
//  PaymentSession+ApplePay.swift
//  hyperswitch
//
//  Created by Harshit Srivastava on 22/10/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
import PassKit

extension PaymentSession {

    /// Whether this device can pay with Apple Pay at all, whatever the payment: PassKit's check,
    /// with no network call. `isApplePaySupported` tells whether this payment takes Apple Pay.
    public func canMakePayment() -> Bool {
        PKPaymentAuthorizationController.canMakePayments()
    }

    /// Whether Apple Pay can pay for this session's payment: its payment methods list enables
    /// Apple Pay and the backend returned an Apple Pay session for it. Called back on the main
    /// thread once that data has loaded; false once the session is closed.
    public func isApplePaySupported(completion: @escaping (Bool) -> Void) {
        onMain { [weak self] in
            guard let self = self, !self.reactRuntime.closed else { return completion(false) }
            let check = WalletSupportCheck(completion: completion)
            check.start(on: self.reactRuntime.makeSurface("HyperHeadless", ["props": self.walletProps()], check))
        }
    }

    public func isApplePaySupported() async -> Bool {
        await withCheckedContinuation { continuation in
            isApplePaySupported { continuation.resume(returning: $0) }
        }
    }

    /// Pays for this session's payment with Apple Pay. The completion fires once, on the main
    /// thread. A launch on a device that cannot pay with Apple Pay (`canMakePayment`), or while
    /// another launch or an intent update is in progress, fails at once.
    public func launchApplePay(completion: @escaping (PaymentResult) -> Void) {
        launchApplePay(rawCompletion: { completion($0.result) })
    }

    public func launchApplePay() async -> PaymentResult {
        await withCheckedContinuation { continuation in
            launchApplePay { continuation.resume(returning: $0) }
        }
    }

    /// `launchApplePay(completion:)` for a pass-through caller: the bundle's raw result out.
    internal func launchApplePay(rawCompletion completion: @escaping (PaymentExitPayload) -> Void) {
        onMain { [weak self] in
            guard let self = self, !self.reactRuntime.closed else {
                return completion(.failed(error: NSError.hyperswitch("SESSION_CLOSED", "The payment session was closed")))
            }
            guard self.canMakePayment() else {
                return completion(.failed(error: NSError.hyperswitch("APPLE_PAY_UNAVAILABLE", "This device cannot pay with Apple Pay")))
            }
            guard self.reactRuntime.updateIntentAttempt == nil else {
                // The confirm would pay the intent that is being replaced.
                return completion(
                    .failed(error: NSError.hyperswitch("UPDATE_IN_PROGRESS", "An intent update is in progress; launch after it completes"))
                )
            }
            guard self.reactRuntime.walletLaunch == nil else {
                return completion(
                    .failed(
                        error: NSError.hyperswitch("ALREADY_IN_PROGRESS", "An Apple Pay payment is already in progress for this session")
                    )
                )
            }
            var props = self.walletProps()
            props["widgetConfirm"] = ["attempt": 1]
            let launch = WalletLaunch { [weak self] payload in
                self?.reactRuntime.walletLaunch = nil
                completion(payload)
            }
            launch.surface = self.reactRuntime.makeSurface("HyperHeadless", ["props": props], launch)
            self.reactRuntime.walletLaunch = launch
        }
    }

    /// Main thread. The props of a wallet-widget surface for the session's current payment.
    private func walletProps() -> [String: Any] {
        [
            "type": "walletWidget",
            "hyperswitchConfig": (try? hyperswitchConfiguration?.toDictionary()) as Any,
            "paymentSessionConfig": (try? paymentSessionConfiguration.toDictionary()) as Any,
            "sdkParams": sdkParams(),
        ]
    }
}

// MARK: - Wallet calls

/// One `isApplePaySupported` call. It runs on a wallet-widget surface of its own, which JS
/// answers through `updateWalletSupport` once the payment's data has loaded. Several can run at
/// once and nothing else holds them, so a check keeps itself until it is answered. Main thread.
internal final class WalletSupportCheck {

    private var completion: ((Bool) -> Void)?
    private var surface: SessionSurface?
    private var kept: WalletSupportCheck?

    init(completion: @escaping (Bool) -> Void) {
        self.completion = completion
    }

    func start(on surface: SessionSurface) {
        self.surface = surface
        kept = self
    }

    /// JS's answer; `false` when the surface ended without one.
    func onSupport(_ supported: Bool) {
        guard let completion = completion else { return }
        self.completion = nil
        surface?.stop()
        surface = nil
        kept = nil
        completion(supported)
    }
}

/// One `launchApplePay` call. It runs on a wallet-widget surface of its own, whose first props
/// ask for the payment, and JS answers once through `exitHeadless`. The session holds the launch
/// in flight. Main thread.
internal final class WalletLaunch {

    var surface: SessionSurface?
    private var completion: ((PaymentExitPayload) -> Void)?

    init(completion: @escaping (PaymentExitPayload) -> Void) {
        self.completion = completion
    }

    func onExit(_ payload: PaymentExitPayload) {
        guard let completion = completion else { return }
        self.completion = nil
        surface?.stop()
        surface = nil
        completion(payload)
    }

    /// The session was closed or released.
    func stop(failing error: NSError) {
        onExit(.failed(error: error))
    }
}
