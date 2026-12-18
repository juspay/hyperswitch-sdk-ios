//
//  LogBuilder.swift
//  hyperswitch
//
//  Created by Kuntimaddi Manideep on 24/01/25.
//

import Foundation

package class LogBuilder {

    /// The id every log of this run carries, native and JavaScript: made once and reused.
    package static let sessionId: String = "hyp_" + UUID().uuidString.lowercased()

    package init() {}

    private var timestamp: String = ""
    private var logType: LogType = .INFO
    private var component: String = "MOBILE"
    private var category: LogCategory = .OTA_LIFE_CYCLE
    private var version: String = SDKVersion.current
    private var codePushVersion: String = ""  // MARK: replace with hyperOTAVersion
    private var clientCoreVersion: String = ""
    private var value: String = ""
    private var internalMetadata: String = ""
    private var sessionId: String = LogBuilder.sessionId
    private var merchantId: String = ""
    private var paymentId: String = ""
    private var authenticationId: String = ""
    private var appId: String? = nil
    private var platform: String = "IOS"
    private var userAgent: String = ""
    private var eventName: EventName = .hyperOTAInit
    private var latency: String? = nil
    private var firstEvent: Bool = false
    private var paymentMethod: String? = nil
    private var paymentExperience: String? = nil
    private var source: String = ""

    package func setLogType(_ logType: String) -> LogBuilder {
        switch logType.uppercased() {
        case "ERROR":
            self.logType = .ERROR
            break
        case "WARNING":
            self.logType = .WARNING
            break
        case "DEBUG":
            self.logType = .DEBUG
            break
        default:
            self.logType = .INFO
        }
        return self
    }

    package func setClientCoreVersion(_ clientCoreVersion: String) -> LogBuilder {
        self.clientCoreVersion = clientCoreVersion
        return self
    }

    package func setValue(_ value: String) -> LogBuilder {
        self.value = value
        return self
    }

    package func setEventName(_ eventName: EventName) -> LogBuilder {
        self.eventName = eventName
        return self
    }

    package func setCategory(_ category: LogCategory) -> LogBuilder {
        self.category = category
        return self
    }

    package func setPaymentId(_ paymentId: String) -> LogBuilder {
        self.paymentId = paymentId
        return self
    }

    package func setAuthenticationId(_ authenticationId: String) -> LogBuilder {
        self.authenticationId = authenticationId
        return self
    }

    package func setSessionId(_ sessionId: String) -> LogBuilder {
        self.sessionId = sessionId
        return self
    }

    package func build() -> LogPayload {
        self.timestamp = String(Int(Date().timeIntervalSince1970 * 1000))
        return LogPayload(
            timestamp: timestamp,
            log_type: logType,
            component: component,
            category: category,
            version: version,
            code_push_version: codePushVersion,
            client_core_version: clientCoreVersion,
            value: value,
            internal_metadata: internalMetadata,
            session_id: sessionId,
            merchant_id: merchantId,
            payment_id: paymentId,
            authentication_id: authenticationId,
            app_id: appId,
            platform: platform,
            user_agent: userAgent,
            event_name: eventName,
            latency: latency,
            first_event: firstEvent ? "true" : "false",
            payment_method: paymentMethod,
            payment_experience: paymentExperience,
            source: source
        )
    }

    // The lifecycle events that happen before the SDK's JavaScript runs.

    private static let initialisedLock = NSLock()
    private static var initialisedLogged = false

    /// Once per process.
    package static func logSdkInitialised() {
        initialisedLock.lock()
        let alreadyLogged = initialisedLogged
        initialisedLogged = true
        initialisedLock.unlock()
        guard !alreadyLogged else { return }
        logLifecycle(.sdkInitialised, ["origin": Bundle.main.bundleIdentifier ?? ""])
    }

    /// The merchant asked for a surface to be shown.
    package static func logSdkPresentCalled(componentType: String) {
        logLifecycle(.sdkPresentCalled, ["componentType": componentType])
    }

    /// The surface's view exists on screen.
    package static func logSdkPresented(componentType: String) {
        logLifecycle(.sdkPresented, ["componentType": componentType])
    }

    private static func logLifecycle(_ eventName: EventName, _ value: [String: String]) {
        let data = try? JSONSerialization.data(withJSONObject: value)
        let json = data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        LogManager.addLog(
            LogBuilder()
                .setLogType("INFO")
                .setCategory(.USER_EVENT)
                .setEventName(eventName)
                .setValue(json)
                .build()
        )
    }
}
