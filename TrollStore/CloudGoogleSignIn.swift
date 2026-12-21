import Foundation
import Combine
import AuthenticationServices
import CryptoKit
import UIKit

@MainActor
final class CloudGoogleSignIn: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    // Configure this with the iOS OAuth client ID from Google Cloud Console.
    private let clientID = "REPLACE_WITH_GOOGLE_IOS_CLIENT_ID.apps.googleusercontent.com"
    private var authSession: ASWebAuthenticationSession?

    var isConfigured: Bool {
        !clientID.hasPrefix("REPLACE_WITH_") && clientID.hasSuffix(".apps.googleusercontent.com")
    }

    private var callbackScheme: String {
        let prefix = clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(prefix)"
    }

    private var redirectURI: String { "\(callbackScheme):/oauth2redirect" }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: \.isKeyWindow) ?? UIWindow(frame: .zero)
    }

    func signIn() async throws -> String {
        guard isConfigured else {
            throw NSError(domain: "CloudGoogleSignIn", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Google Cloud chưa được cấu hình OAuth Client ID cho ứng dụng."
            ])
        }

        let verifier = UUID().uuidString.replacingOccurrences(of: "-", with: "") +
            UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
        let state = UUID().uuidString

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]

        guard let authURL = components.url else {
            throw NSError(domain: "CloudGoogleSignIn", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Không tạo được địa chỉ đăng nhập Google."
            ])
        }

        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: callbackScheme) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: NSError(domain: "CloudGoogleSignIn", code: 3, userInfo: [
                        NSLocalizedDescriptionKey: "Google không trả về kết quả đăng nhập."
                    ]))
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            authSession = session
            if !session.start() {
                continuation.resume(throwing: NSError(domain: "CloudGoogleSignIn", code: 4, userInfo: [
                    NSLocalizedDescriptionKey: "Không thể mở cửa sổ đăng nhập Google."
                ]))
            }
        }

        guard let callback = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              callback.queryItems?.first(where: { $0.name == "state" })?.value == state,
              let code = callback.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw NSError(domain: "CloudGoogleSignIn", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "Phản hồi đăng nhập Google không hợp lệ."
            ])
        }

        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody([
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirectURI,
            "grant_type": "authorization_code"
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idToken = payload["id_token"] as? String, !idToken.isEmpty else {
            throw NSError(domain: "CloudGoogleSignIn", code: 6, userInfo: [
                NSLocalizedDescriptionKey: "Google không cấp ID token. Kiểm tra OAuth Client ID và URL Scheme."
            ])
        }
        return idToken
    }

    private func formBody(_ values: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let body = values.keys.sorted().map { key in
            let value = values[key] ?? ""
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
