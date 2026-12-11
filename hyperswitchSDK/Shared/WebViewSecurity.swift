//
//  WebViewSecurity.swift
//  hyperswitch
//
//  Created by Harshit Srivastava on 11/12/26.
//

import Foundation
import WebKit

package enum WebViewSecurity {

    /// `value` as a JavaScript string literal, quotes included.
    ///
    /// Every value that is written into JavaScript source goes through this: whatever it holds, it
    /// stays inside the literal. The result is also safe inside an inline `<script>` element.
    package static func javaScriptString(_ value: String) -> String {
        // A JSON string is a JavaScript string literal.
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed),
            let literal = String(data: data, encoding: .utf8)
        else { return "\"\"" }
        return
            literal
            .replacingOccurrences(of: "<", with: "\\u003C")
            .replacingOccurrences(of: ">", with: "\\u003E")
            .replacingOccurrences(of: "&", with: "\\u0026")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }

    /// `value` escaped for a quoted HTML attribute.
    package static func htmlAttribute(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    package static func isSameDocument(_ url: URL?, _ other: URL?) -> Bool {
        guard let url = url.flatMap(withoutFragment), let other = other.flatMap(withoutFragment) else { return false }
        return url == other
    }

    private static func withoutFragment(_ url: URL) -> String? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return nil }
        components.fragment = nil
        if components.path.isEmpty { components.path = "/" }
        return components.string
    }
}

extension WKFrameInfo {

    /// Whether this is a main frame showing a document from `url`'s origin (scheme, host and port).
    package func isMainFrame(atOriginOf url: URL) -> Bool {
        guard isMainFrame,
            let scheme = url.scheme?.lowercased(),
            let host = url.host?.lowercased(), !host.isEmpty
        else { return false }
        // WKSecurityOrigin reports 0 for the scheme's default port.
        let defaultPort = scheme == "https" ? 443 : scheme == "http" ? 80 : nil
        let port = url.port == defaultPort ? 0 : url.port ?? 0
        return securityOrigin.protocol.lowercased() == scheme
            && securityOrigin.host.lowercased() == host
            && securityOrigin.port == port
    }
}
