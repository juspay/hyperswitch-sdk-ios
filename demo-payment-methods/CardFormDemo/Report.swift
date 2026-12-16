import Foundation
import HyperswitchPaymentMethods

/// Everything the "What happened" sheet shows for one card form, in order. Secrets are masked before
/// they get here: only field names and the values in `Mask.visible` are kept.
@MainActor
final class Report: ObservableObject {
    struct Fact: Identifiable {
        let name: String
        let value: String
        var id: String { name }
    }

    struct Event: Identifiable {
        let id = UUID()
        let time = Date()
        let text: String
    }

    struct Outcome {
        let succeeded: Bool
        let facts: [Fact]
    }

    let nextRequest: NextRequest

    @Published var appCall: APICall?
    @Published var hyperswitchCalls: [APICall] = []
    @Published private(set) var setup: [Fact] = []
    @Published private(set) var formStatus: CardForm.Status?
    @Published private(set) var formState: [Fact] = []
    @Published private(set) var events: [Event] = []
    @Published private(set) var outcome: Outcome?

    init(nextRequest: NextRequest) {
        self.nextRequest = nextRequest
    }

    func reset() {
        appCall = nil
        hyperswitchCalls = []
        setup = []
        formStatus = nil
        formState = []
        events = []
        outcome = nil
    }

    func recordSetup(_ session: PaymentMethodSessionConfiguration) {
        setup = [
            Fact(name: "publishableKey", value: Mask.dots),
            Fact(name: "profileId", value: HyperswitchKeys.profileId.isEmpty ? "not set" : Mask.dots),
            Fact(name: "environment", value: ".sandbox"),
        ]
        switch session.vaultDetails {
        case .hyperswitch:
            setup.append(Fact(name: "vaultDetails", value: ".hyperswitch(sdkAuthorization: \(Mask.dots))"))
        case .vgs(_, let environment, _, _):
            setup.append(Fact(name: "vaultDetails", value: ".vgs(vaultId: \(Mask.dots), environment: \(environment ?? "nil"))"))
        @unknown default:
            break
        }
        setup.append(Fact(name: "appearance", value: "CardForm.Appearance.checkout"))
        setup.append(Fact(name: "locale", value: session.locale ?? "device language"))
    }

    func record(_ event: String, status: CardForm.Status?) {
        formStatus = status
        events.append(Event(text: event))
        events = events.suffix(12)
    }

    func record(_ state: CardFormState) {
        let card = state.card
        formState = [
            Fact(name: "isComplete", value: "\(state.isComplete)"),
            Fact(name: "isValid", value: "\(state.isValid)"),
            Fact(name: "brand", value: card.brand ?? "nil"),
            Fact(name: "bin", value: card.bin ?? "nil"),
            Fact(name: "extendedBin", value: card.extendedBin ?? "nil"),
            Fact(name: "last4", value: card.last4 ?? "nil"),
            Fact(name: "formattedExpiry", value: card.formattedExpiry ?? "nil"),
        ]
        for type in CardElementType.allCases {
            if let error = state.fields[type]?.error {
                formState.append(Fact(name: "\(type).error", value: error))
            }
        }
    }

    func record(_ card: TokenizedCard, status: CardForm.Status?) {
        formStatus = status
        outcome = Outcome(succeeded: true, facts: Self.facts(of: card))
    }

    func record(_ error: TokenizeError, status: CardForm.Status?) {
        formStatus = status
        outcome = Outcome(succeeded: false, facts: [
            Fact(name: "kind", value: ".\(error.kind)"),
            Fact(name: "code", value: error.code),
            Fact(name: "message", value: error.message),
        ])
    }

    private static func facts(of card: TokenizedCard) -> [Fact] {
        var facts = [Fact(name: "vaultType", value: card.vaultType ?? "nil")]
        facts += card.tokens.keys.sorted().map { Fact(name: "tokens[\"\($0)\"]", value: Mask.dots) }
        if let details = card.card {
            facts += [
                Fact(name: "card.brand", value: details.brand ?? "nil"),
                Fact(name: "card.bin", value: details.bin ?? "nil"),
                Fact(name: "card.extendedBin", value: details.extendedBin ?? "nil"),
                Fact(name: "card.last4", value: details.last4 ?? "nil"),
                Fact(name: "card.expiryMonth", value: details.expiryMonth ?? "nil"),
                Fact(name: "card.expiryYear", value: details.expiryYear ?? "nil"),
            ]
        } else {
            facts.append(Fact(name: "card", value: "nil"))
        }
        facts.append(Fact(name: "savedCard", value: card.savedCard == nil ? "nil" : "present"))
        let rawKeys = (card.raw as? [String: Any])?.keys.sorted().joined(separator: ", ")
        facts.append(Fact(name: "raw (keys only)", value: rawKeys ?? "nil"))
        return facts
    }
}

/// One HTTP call, ready to show.
struct APICall: Identifiable {
    let id = UUID()
    let step: String // empty for the app's own call
    let method: String
    let url: String
    let headers: String?
    let request: String?
    let status: Int? // nil: no answer
    let duration: Int
    let note: String?
    let response: String?

    var succeeded: Bool { (200..<300).contains(status ?? 0) }
    var summary: String { "\(status.map { "HTTP \($0)" } ?? "No answer") · \(duration) ms" }
}

extension APICall {
    /// The app's own call to the server.
    init(request: URLRequest, startedAt: Date, status: Int?, response: Data?) {
        self.init(
            step: "",
            method: request.httpMethod ?? "GET",
            url: request.url?.absoluteString ?? "",
            headers: nil,
            request: nil,
            status: status,
            duration: Int(Date().timeIntervalSince(startedAt) * 1000),
            note: nil,
            response: response
                .flatMap { try? JSONSerialization.jsonObject(with: $0) }
                .flatMap { prettyJSON(Mask.apply(to: $0)) }
        )
    }

    /// The reply of GET /api/calls. The server has already masked the values.
    static func list(from data: Data) -> [APICall] {
        let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let calls = reply?["calls"] as? [[String: Any]] ?? []
        return calls.map { call in
            APICall(
                step: call["step"] as? String ?? "",
                method: call["method"] as? String ?? "",
                url: call["url"] as? String ?? "",
                headers: prettyJSON(call["headers"]),
                request: prettyJSON(call["request"]),
                status: call["status"] as? Int,
                duration: call["duration_ms"] as? Int ?? 0,
                note: call["note"] as? String,
                response: prettyJSON(call["response"])
            )
        }
    }
}

private func prettyJSON(_ value: Any?) -> String? {
    guard let value = value, JSONSerialization.isValidJSONObject(value),
          let data = try? JSONSerialization.data(
              withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
          )
    else { return nil }
    return String(decoding: data, as: UTF8.self)
}

enum Mask {
    static let dots = "••••"

    /// The only text values that are shown. Everything else is replaced, so a new field is never leaked.
    private static let visible: Set<String> = [
        "vault_type", "card_network", "last4_digits", "expiry_month", "expiry_year", "error",
    ]

    static func apply(to value: Any, key: String = "") -> Any {
        switch value {
        case let object as [String: Any]:
            return Dictionary(uniqueKeysWithValues: object.map { ($0, apply(to: $1, key: $0)) })
        case let list as [Any]:
            return list.map { apply(to: $0, key: key) }
        case is String:
            return visible.contains(key) ? value : dots
        default:
            return value
        }
    }
}

/// Guide section "Use the token to pay": what your server sends next. This demo never sends it.
enum NextRequest: String {
    case savedCard = """
    {
      "payment_method": "card",
      "payment_method_type": "credit",
      "payment_token": "token_..."
    }
    """

    case savedCardWithCvc = """
    {
      "payment_method": "card",
      "payment_token": "token_...",
      "payment_method_data": {
        "card_token": {
          "card_cvc_token": "token_..."
        }
      }
    }
    """

    var explanation: String {
        switch self {
        case .savedCard:
            return "payment_token comes from your server's saved-card list."
        case .savedCardWithCvc:
            return "payment_token comes from your server's saved-card list. card_cvc_token is the token from step 5."
        }
    }
}
