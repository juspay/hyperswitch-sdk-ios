import Foundation

// Guide section 1: the app's side of your server

/// POST /api/payment-method-session
struct SessionReply: Decodable {
    let vaultDetails: SessionVaultDetails

    enum CodingKeys: String, CodingKey {
        case vaultDetails = "vault_details"
    }
}

/// POST /api/saved-cards
struct SavedCardsReply: Decodable {
    let vaultDetails: SessionVaultDetails
    let entries: [SavedCardEntry]

    enum CodingKeys: String, CodingKey {
        case vaultDetails = "vault_details"
        case entries = "customer_payment_methods"
    }
}

/// One card from the saved-card list.
struct SavedCardEntry: Decodable {
    let paymentMethodToken: String
    let paymentMethodData: PaymentMethodData?

    var card: Card? { paymentMethodData?.card }
    var cardNetwork: String? { card?.cardNetwork }

    enum CodingKeys: String, CodingKey {
        case paymentMethodToken = "payment_method_token"
        case paymentMethodData = "payment_method_data"
    }

    struct PaymentMethodData: Decodable {
        let card: Card?
    }

    struct Card: Decodable {
        let cardNetwork: String?
        let last4: String?
        let expiryMonth: String?
        let expiryYear: String?

        enum CodingKeys: String, CodingKey {
            case cardNetwork = "card_network"
            case last4 = "last4_digits"
            case expiryMonth = "expiry_month"
            case expiryYear = "expiry_year"
        }
    }
}

enum ServerError: Error {
    case unreachable
    case failed(status: Int)
}

/// Talks to the demo server and writes every call to the report.
@MainActor
struct MerchantServer {
    private static let baseURL = URL(string: "http://localhost:5391")!

    let report: Report

    func createSession() async throws -> SessionReply {
        try await post("api/payment-method-session")
    }

    func savedCards() async throws -> SavedCardsReply {
        try await post("api/saved-cards")
    }

    private func post<Reply: Decodable>(_ path: String) async throws -> Reply {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent(path), timeoutInterval: 20)
        request.httpMethod = "POST"
        let startedAt = Date()

        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            report.appCall = APICall(request: request, startedAt: startedAt, status: nil, response: nil)
            throw ServerError.unreachable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        report.appCall = APICall(request: request, startedAt: startedAt, status: status, response: data)
        showHyperswitchCalls()

        guard status == 200, let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw ServerError.failed(status: status)
        }
        return reply
    }

    /// The calls the server made to Hyperswitch. Only for the report: the card form does not need them.
    private func showHyperswitchCalls() {
        Task {
            let url = Self.baseURL.appendingPathComponent("api/calls")
            guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
            report.hyperswitchCalls = APICall.list(from: data)
        }
    }
}
