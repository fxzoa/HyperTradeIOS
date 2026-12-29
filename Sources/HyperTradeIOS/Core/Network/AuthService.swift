import Foundation

public enum AuthFlowError: LocalizedError, Sendable {
    case invalidEmail
    case invalidCode
    case missingEmailVerification

    public var errorDescription: String? {
        switch self {
        case .invalidEmail: return "Enter a valid email address."
        case .invalidCode: return "Enter the 6-digit numeric verification code."
        case .missingEmailVerification: return "Complete email code verification before 2FA."
        }
    }
}

/// Two-step authentication backend contract:
/// 1) Email -> 6-digit email OTP
/// 2) Google Authenticator (TOTP) -> 6-digit code
public protocol AuthServiceProtocol: Sendable {
    func sendEmailCode(to email: String) async throws
    func verifyEmailCode(email: String, code: String) async throws -> String
    func verifyTotpCode(email: String, emailToken: String, code: String) async throws -> Bool
}

/// Local validation stub for offline UI testing. Does NOT communicate with Hyperliquid/Privy.
public struct LocalTwoStepAuthService: AuthServiceProtocol {
    public init() {}

    public func sendEmailCode(to email: String) async throws {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@"), trimmed.contains(".") else {
            throw AuthFlowError.invalidEmail
        }
    }

    public func verifyEmailCode(email: String, code: String) async throws -> String {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else {
            throw AuthFlowError.invalidCode
        }
        return "local-email-verified-\(email.lowercased())"
    }

    public func verifyTotpCode(email: String, emailToken: String, code: String) async throws -> Bool {
        guard !emailToken.isEmpty else {
            throw AuthFlowError.missingEmailVerification
        }
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else {
            throw AuthFlowError.invalidCode
        }
        return true
    }
}
