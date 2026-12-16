import Foundation

/// Event handlers of one element (or sheet), read when each event arrives. Lifecycle events
/// (`ready`, `focus`, `blur`) never reach `onChange`. Main thread: `HyperModule` resolves the
/// owner on the main queue before it dispatches.
package final class PaymentEventHub {
    package init() {}

    package var onChange: ((PaymentEvent) -> Void)?
    /// `ready` fires once, possibly before a handler is set; a handler set later still runs.
    package var onReady: (() -> Void)? {
        didSet { if readyFired { onReady?() } }
    }
    package var onFocus: (() -> Void)?
    package var onBlur: (() -> Void)?
    private var readyFired = false

    package func dispatch(type: String, payload: [String: Any]) {
        switch type {
        case "ready":
            readyFired = true
            onReady?()
        case "focus": onFocus?()
        case "blur": onBlur?()
        default:
            guard let event = PaymentEvent(eventName: type, rawPayload: payload) else { return }
            onChange?(event)
        }
    }
}
