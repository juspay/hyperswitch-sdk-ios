//
//  PaymentExitPayload.swift
//  HyperswitchShared
//
//  Created by Harshit Srivastava on 16/10/26.
//

import Foundation

/// A result as the bundle reports it (the spec's `PaymentExitResult`). Result callbacks are kept
/// and settled in this form: a public API hands its caller `result`, a pass-through one (an
/// embedder's glue, such as the React Native wrapper's) the payload itself.
package struct PaymentExitPayload {
    package let status: String
    package let type: String?
    package let code: String?
    package let message: String?
    /// The result this was made from, when the SDK settled it and not the bundle.
    private let source: PaymentResult?

    package init(status: String, type: String?, code: String?, message: String?) {
        self.init(status: status, type: type, code: code, message: message, source: nil)
    }

    /// [result] in the bundle's shape, for a result the SDK settles itself.
    package init(_ result: PaymentResult) {
        switch result {
        case .completed(let data):
            self.init(status: data, type: nil, code: nil, message: nil, source: result)
        case .canceled:
            self.init(status: "cancelled", type: nil, code: nil, message: nil, source: result)
        case .failed(let error):
            let error = error as NSError
            let message = error.userInfo["message"] as? String ?? error.localizedDescription
            self.init(status: "failed", type: nil, code: error.domain, message: message, source: result)
        }
    }

    private init(status: String, type: String?, code: String?, message: String?, source: PaymentResult?) {
        self.status = status
        self.type = type
        self.code = code
        self.message = message
        self.source = source
    }

    package static func failed(error: Error) -> PaymentExitPayload {
        PaymentExitPayload(.failed(error: error))
    }

    package var result: PaymentResult {
        source ?? PaymentResult.from(status: status, code: code, message: message)
    }
}
