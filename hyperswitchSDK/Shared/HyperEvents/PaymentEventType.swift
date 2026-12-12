//
//  PaymentEventType.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/04/26.
//

import Foundation

/// Events a merchant can list in `Configuration.subscriptionEvents`; nothing is emitted for the rest.
public enum PaymentEventType: String, CaseIterable, Encodable, Sendable {
    case cardDetailsChange
    case paymentMethodChange
    case formStatusChange
    case billingDetailsChange
    case cvcStatusChange
}

/// Delivered to `onChange`; pattern-match on the typed payload for its fields.
public struct PaymentEvent: Sendable {
    public let payload: PaymentEventData
    public var eventName: PaymentEventType {
        switch payload {
        case .cardDetailsChange: return .cardDetailsChange
        case .paymentMethodChange: return .paymentMethodChange
        case .formStatusChange: return .formStatusChange
        case .billingDetailsChange: return .billingDetailsChange
        case .cvcStatusChange: return .cvcStatusChange
        }
    }

    public init(payload: PaymentEventData) {
        self.payload = payload
    }

    /// Decodes an event as the bundle sends it; nil for an unknown name or a malformed payload.
    package init?(eventName: String, rawPayload: [String: Any]) {
        guard let type = PaymentEventType(rawValue: eventName),
            let payload = PaymentEventData.from(type: type, payload: rawPayload)
        else { return nil }
        self.init(payload: payload)
    }
}
