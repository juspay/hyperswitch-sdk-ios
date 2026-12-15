//
//  CardForm.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
import UIKit

public final class CardForm {

    /// Configuration for a card form
    public struct Configuration {

        public init(appearance: Appearance = Appearance(), unstyled: Bool? = nil, readyTimeout: TimeInterval? = nil) {
            self.appearance = appearance
            self.unstyled = unstyled
            self.readyTimeout = readyTimeout
        }

        /// Describes the appearance of the fields. A value set here overrides the session's.
        public var appearance: Appearance

        /// Opts every field out of the default styling. A field's own option wins.
        public var unstyled: Bool?

        /// How long a `tokenize()` called before the form is ready waits for it, in seconds. Defaults to 10.
        public var readyTimeout: TimeInterval?
    }

    public enum Status { case initializing, ready, tokenizing, error }

    /// The fields can take input and `tokenize()` can run.
    public var onReady: (() -> Void)?
    public var onChange: ((CardFormState) -> Void)?

    /// The form cannot work, or one of its fields could not be shown. A failed field is named by
    /// `CardFormError.elementType`, and the form keeps running without it.
    public var onError: ((CardFormError) -> Void)?

    /// The latest card-free snapshot, or nil before the first field has reported.
    public private(set) var state: CardFormState?

    public var isReady: Bool {
        if case .ready = phase { return true }
        return false
    }

    public var status: Status {
        switch phase {
        case .opening: return .initializing
        case .ready: return tokenizeCompletion == nil ? .ready : .tokenizing
        case .failed: return .error
        }
    }

    private enum Phase {
        case opening
        case ready
        case failed(String)
    }

    private var phase = Phase.opening
    private var initialProperties: [String: Any] = [:]
    private var tokenizeSequence = 0
    private var tokenizeCompletion: ((TokenizeResult) -> Void)?

    /// What a field of this form starts from when its own option is nil.
    internal let unstyled: Bool?
    internal let host: PaymentMethodsHost
    private var surface: HeadlessSurface?

    /// The root tag of the form's surface, which its fields carry.
    internal var formTag: Int? { surface?.rootTag }

    internal init(
        hyperswitchConfiguration: HyperswitchConfiguration,
        sessionConfiguration: PaymentMethodSessionConfiguration,
        configuration: Configuration,
        host: PaymentMethodsHost = .shared
    ) {
        self.host = host
        self.unstyled = configuration.unstyled

        var props: [String: Any] = [
            "type": PaymentMethodsProtocol.formType,
            "protocolVersion": PaymentMethodsProtocol.version,
            "hyper": hyperswitchConfiguration.paymentMethodsDictionary(),
            "appearance": configuration.appearance.toDictionary(over: sessionConfiguration.appearance),
        ]
        props["vaultDetails"] = try? sessionConfiguration.vaultDetails.toDictionary()
        props["locale"] = sessionConfiguration.locale
        props["readyTimeoutMs"] = configuration.readyTimeout.map { $0 * 1000 }

        // A root that never joins a window. Stopping it is what ends the form in the bundle.
        self.initialProperties = ["props": props]
        self.surface = HeadlessSurface(
            host: host,
            moduleName: PaymentMethodsProtocol.formComponent,
            initialProperties: initialProperties,
            owner: self
        )
    }

    deinit {
        // A released form stops its surface and fails the tokenize still waiting on it.
        let surface = self.surface
        let completion = self.tokenizeCompletion
        DispatchQueue.main.async {
            completion?(.failure(.local("form_unavailable", "The card form was released.")))
            surface?.stop()
        }
    }

    // MARK: Tokenize

    /// Sends the card to the vault and returns its token. Never throws: a failure is a
    /// `.failure`. `providerData` is passed to the vault's tokenize call and must hold only JSON
    /// values. One tokenize runs at a time; a second fails with `tokenize_in_progress`.
    public func tokenize(providerData: [String: Any]? = nil) async -> TokenizeResult {
        await withCheckedContinuation { continuation in
            tokenize(providerData: providerData) { continuation.resume(returning: $0) }
        }
    }

    public func tokenize(providerData: [String: Any]? = nil, completion: @escaping (TokenizeResult) -> Void) {
        onMain { [self] in
            if case .failed(let message) = phase {
                completion(.failure(.local("form_unavailable", message)))
                return
            }
            guard tokenizeCompletion == nil else {
                completion(.failure(.local("tokenize_in_progress", "This form is already tokenizing.")))
                return
            }
            if let providerData, !JSONSerialization.isValidJSONObject(providerData) {
                completion(.failure(.local("invalid_provider_data", "providerData holds a value JSON cannot carry.")))
                return
            }
            tokenizeCompletion = completion
            tokenizeSequence += 1
            var request: [String: Any] = ["attempt": tokenizeSequence]
            request["providerData"] = providerData
            // Asked before the form is ready, it waits for it in the bundle, up to `readyTimeout`.
            var inner = initialProperties["props"] as? [String: Any] ?? [:]
            inner["tokenize"] = request
            initialProperties["props"] = inner
            surface?.updateProps(initialProperties)
        }
    }

    private func resolveTokenize(_ result: TokenizeResult) {
        let completion = tokenizeCompletion
        tokenizeCompletion = nil
        completion?(result)
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

extension CardForm: PaymentMethodsEventTarget {

    internal func paymentMethodsEvent(_ name: String, payload: [String: Any]) {
        switch name {
        case PaymentMethodsProtocol.FormEvent.ready:
            guard case .opening = phase else { return }
            phase = .ready
            onReady?()

        case PaymentMethodsProtocol.FormEvent.change:
            let next = CardFormState(payload)
            guard next != state else { return }
            state = next
            onChange?(next)

        case PaymentMethodsProtocol.FormEvent.error:
            // The form has ended in the bundle: stop its root and answer a pending tokenize.
            let message = payload["message"] as? String ?? "The card form could not be shown."
            phase = .failed(message)
            surface?.stop()
            resolveTokenize(.failure(.local("form_unavailable", message)))
            onError?(CardFormError(message: message))

        case PaymentMethodsProtocol.FormEvent.tokenizeResult:
            // A result for another attempt is not this tokenize's.
            guard (payload["attempt"] as? NSNumber)?.intValue == tokenizeSequence else { return }
            resolveTokenize(TokenizeResult(payload["result"] as? [String: Any] ?? [:]))

        default:
            break
        }
    }
}
