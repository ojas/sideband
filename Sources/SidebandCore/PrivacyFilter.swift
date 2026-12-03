import Foundation

public enum PrivacyFilter {
    public struct Result: Sendable { public let text: String; public let redactions: Int; public let truncated: Bool }

    /// Best-effort filtering, not a guarantee. The editable preview is the final source of truth.
    public static func sanitize(_ input: String, limit: Int = 40_000) -> Result {
        var text = input
        var count = 0
        let patterns = [
            #"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----[\s\S]*?(?:-----END (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|\z)"#,
            #"\b(?:sk-(?:proj-)?[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[A-Z0-9]{16})\b"#,
            #"(?i)(?:authorization\s*:\s*(?:bearer|basic)\s+)[A-Za-z0-9+/_.=-]+"#,
            #"(?i)\b(?:[A-Z0-9_]*(?:API_KEY|ACCESS_KEY|SECRET|TOKEN|PASSWORD|PASSWD)[A-Z0-9_]*)\s*[=:]\s*(?:"[^"\n]*"|'[^'\n]*'|[^\s;]+)"#,
            #"(?i)\b(?:https?|postgres(?:ql)?|mysql|redis)://[^\s/@:]+:[^\s/@]+@"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            count += regex.numberOfMatches(in: text, range: range)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "[REDACTED]")
        }
        // Strip terminal control sequences even from edited/pasted context.
        for pattern in [#"\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)"#, #"\x1B\[[0-?]*[ -/]*[@-~]"#] {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            }
        }
        let truncated = text.count > max(1, limit)
        if truncated { text = "[Earlier context omitted]\n" + text.suffix(max(1, limit)) }
        return Result(text: text, redactions: count, truncated: truncated)
    }
}
