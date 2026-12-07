import Foundation

/* Payloads encode in the shape the bundle emits them, for wrapper bridges: a field without a
   value is `null`, never left out. Payloads whose fields always have a value use the
   synthesized encoder. */

// MARK: - PaymentEventData -> its payload

extension PaymentEventData: Encodable {
    public func encode(to encoder: Encoder) throws {
        switch self {
        case .cardDetailsChange(let data): try data.encode(to: encoder)
        case .paymentMethodChange(let data): try data.encode(to: encoder)
        case .formStatusChange(let data): try data.encode(to: encoder)
        case .billingDetailsChange(let data): try data.encode(to: encoder)
        case .cvcStatusChange(let data): try data.encode(to: encoder)
        }
    }

    /// The payload as a JSON dictionary, for wrapper bridges.
    public func toDictionary() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(self),
            let dictionary = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return [:] }
        return dictionary
    }
}

// MARK: - CardDetailsChange -> { bin, extendedBin, last4, brand, expiry…, is…Complete/Valid }

extension PaymentEventData.CardDetailsChange: Encodable {
    private enum Keys: String, CodingKey {
        case bin, extendedBin, last4, brand, expiryMonth, expiryYear, formattedExpiry
        case isCardNumberComplete, isCardNumberValid, isExpiryComplete, isExpiryValid, isCvcComplete
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(bin, forKey: .bin)
        try c.encode(extendedBin, forKey: .extendedBin)
        try c.encode(last4, forKey: .last4)
        try c.encode(brand, forKey: .brand)
        try c.encode(expiryMonth, forKey: .expiryMonth)
        try c.encode(expiryYear, forKey: .expiryYear)
        try c.encode(formattedExpiry, forKey: .formattedExpiry)
        try c.encode(isCardNumberComplete, forKey: .isCardNumberComplete)
        try c.encode(isCardNumberValid, forKey: .isCardNumberValid)
        try c.encode(isExpiryComplete, forKey: .isExpiryComplete)
        try c.encode(isExpiryValid, forKey: .isExpiryValid)
        try c.encode(isCvcComplete, forKey: .isCvcComplete)
    }
}

// MARK: - BillingDetailsChange -> { country, state, postalCode }

extension PaymentEventData.BillingDetailsChange: Encodable {
    private enum Keys: String, CodingKey {
        case country, state, postalCode
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(country, forKey: .country)
        try c.encode(state, forKey: .state)
        try c.encode(postalCode, forKey: .postalCode)
    }
}
