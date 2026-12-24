import Foundation
import Combine
import Security

struct APIUser: Decodable {
    let id: String
    let email: String
    let role: String
    let usedBytes: Int64
}

struct APIMessageResponse: Decodable {
    let message: String
}

struct AuthResponse: Decodable {
    let token: String
    let user: APIUser
    let quotaBytes: Int64
}

struct CloudFile: Decodable, Identifiable {
    let id: String
    let originalName: String
    let mimeType: String
    let sizeBytes: Int64
    let createdAt: String
}

struct CloudFilesResponse: Decodable {
    let files: [CloudFile]
    let usedBytes: Int64
    let quotaBytes: Int64
}

struct AdminOverview: Decodable {
    let users: Int
    let files: Int
    let licenses: Int
    let storedBytes: Int64
    let perUserQuotaBytes: Int64
}

struct LicenseCreated: Decodable {
    let id: String
    let code: String
    let plan: String
    let expiresAt: String
}

struct VIPStatus: Decodable {
    let active: Bool
    let plan: String?
    let expiresAt: String?
}

struct LicenseRequestItem: Decodable, Identifiable {
    let id: String
    let status: String
    let createdAt: String
    let reviewedAt: String?
    let note: String?
    let userId: String
    let email: String
}

struct LicenseRequestsResponse: Decodable {
    let requests: [LicenseRequestItem]
}

struct EntitlementItem: Decodable, Identifiable {
    let id: String
    let userId: String
    let email: String
    let mode: String
    let status: String
    let grantedAt: String
    let expiresAt: String?
    let revokedAt: String?
}

struct EntitlementsResponse: Decodable {
    let entitlements: [EntitlementItem]
}

struct EntitlementGrant: Decodable {
    let id: String
    let userId: String
    let mode: String
    let status: String
    let expiresAt: String?
}

private struct APIErrorResponse: Decodable {
    let error: String
}

private enum TokenVault {
    private static let service = "com.dophuong3308.trollstore.vip"
    private static let account = "api-bearer-token"

    static func save(_ token: String) throws {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ] as CFDictionary)
    }
}

@MainActor
final class RemoteAPI: ObservableObject {
    @Published private(set) var isAuthenticated = TokenVault.read() != nil
    private let session = URLSession.shared

    func login(base: String, email: String, password: String) async throws -> AuthResponse {
        let response: AuthResponse = try await send(
            base: base, path: "/api/auth/login", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["email": email, "password": password]),
            authenticated: false
        )
        try TokenVault.save(response.token)
        isAuthenticated = true
        return response
    }

    func register(base: String, email: String, password: String) async throws -> AuthResponse {
        let response: AuthResponse = try await send(
            base: base, path: "/api/auth/register", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["email": email, "password": password]),
            authenticated: false
        )
        try TokenVault.save(response.token)
        isAuthenticated = true
        return response
    }

    /// Exchanges a provider-issued Google or Apple identity token for the app's API session.
    /// The backend verifies the token signature, issuer, audience, and verified email.
    func signInWithProvider(base: String, provider: String, idToken: String) async throws -> AuthResponse {
        guard provider == "google" || provider == "apple" else {
            throw NSError(domain: "TrollStoreAPI", code: 4, userInfo: [NSLocalizedDescriptionKey: "Nhà cung cấp đăng nhập không được hỗ trợ."])
        }
        guard !idToken.isEmpty, idToken.count <= 10000 else {
            throw NSError(domain: "TrollStoreAPI", code: 5, userInfo: [NSLocalizedDescriptionKey: "Mã xác thực nhà cung cấp không hợp lệ."])
        }
        let response: AuthResponse = try await send(
            base: base,
            path: "/api/auth/\(provider)",
            method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["idToken": idToken]),
            authenticated: false
        )
        try TokenVault.save(response.token)
        isAuthenticated = true
        return response
    }

    func requestPasswordReset(base: String, email: String) async throws -> APIMessageResponse {
        try await send(
            base: base, path: "/api/auth/password-reset/request", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["email": email]),
            authenticated: false
        )
    }

    func confirmPasswordReset(base: String, token: String, newPassword: String) async throws -> APIMessageResponse {
        try await send(
            base: base, path: "/api/auth/password-reset/confirm", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["token": token, "password": newPassword]),
            authenticated: false
        )
    }

    func logout() {
        TokenVault.clear()
        isAuthenticated = false
    }

    func adminOverview(base: String) async throws -> AdminOverview {
        try await send(base: base, path: "/api/admin/overview", method: "GET", body: nil)
    }

    func createLicense(base: String, durationDays: Int) async throws -> LicenseCreated {
        try await send(
            base: base, path: "/api/admin/licenses", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["durationDays": durationDays])
        )
    }

    func licenseRequests(base: String) async throws -> LicenseRequestsResponse {
        try await send(base: base, path: "/api/admin/license-requests", method: "GET", body: nil)
    }

    func entitlements(base: String) async throws -> EntitlementsResponse {
        try await send(base: base, path: "/api/admin/entitlements", method: "GET", body: nil)
    }

    func approveLicenseRequest(base: String, requestID: String, permanent: Bool, durationDays: Int = 30) async throws -> EntitlementGrant {
        var payload: [String: Any] = ["mode": permanent ? "permanent" : "timed"]
        if !permanent { payload["durationDays"] = durationDays }
        return try await send(
            base: base, path: "/api/admin/license-requests/\\(requestID)/approve", method: "POST",
            body: try JSONSerialization.data(withJSONObject: payload)
        )
    }

    func rejectLicenseRequest(base: String, requestID: String, note: String = "") async throws {
        struct Success: Decodable { let ok: Bool; let status: String }
        let _: Success = try await send(
            base: base, path: "/api/admin/license-requests/\\(requestID)/reject", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["note": note])
        )
    }

    func revokeEntitlement(base: String, entitlementID: String) async throws {
        struct Success: Decodable { let ok: Bool; let status: String }
        let _: Success = try await send(
            base: base, path: "/api/admin/entitlements/\\(entitlementID)/revoke", method: "POST", body: nil
        )
    }

    func activateVIP(base: String, code: String) async throws -> VIPStatus {
        try await send(
            base: base, path: "/api/vip/activate", method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["code": code])
        )
    }

    func vipStatus(base: String) async throws -> VIPStatus {
        try await send(base: base, path: "/api/vip/status", method: "GET", body: nil)
    }

    func cloudFiles(base: String) async throws -> CloudFilesResponse {
        try await send(base: base, path: "/api/cloud/files", method: "GET", body: nil)
    }

    func upload(base: String, file: URL) async throws {
        let hasAccess = file.startAccessingSecurityScopedResource()
        defer { if hasAccess { file.stopAccessingSecurityScopedResource() } }
        let boundary = "TrollStoreBoundary-\(UUID().uuidString)"
        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent("upload-\(UUID().uuidString).multipart")
        let name = file.lastPathComponent.replacingOccurrences(of: "\"", with: "_")
        let mime = UTTypeHelper.mimeType(for: file.pathExtension)
        FileManager.default.createFile(atPath: temporary.path, contents: nil)
        do {
            let output = try FileHandle(forWritingTo: temporary)
            let input = try FileHandle(forReadingFrom: file)
            defer {
                try? output.close()
                try? input.close()
                try? FileManager.default.removeItem(at: temporary)
            }
            try output.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
            while let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty {
                try output.write(contentsOf: chunk)
            }
            try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
            try output.close()

            var request = try makeRequest(base: base, path: "/api/cloud/upload", method: "POST", authenticated: true)
            request.timeoutInterval = 3600
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            let (_, response) = try await session.upload(for: request, fromFile: temporary)
            try validate(response)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    func downloadFile(base: String, fileID: String, fileName: String) async throws -> URL {
        // The restore endpoint streams the original bytes; the server transparently
        // decompresses gzip backups and enforces per-user ownership.
        var request = try makeRequest(
            base: base, path: "/api/cloud/files/\(fileID)/restore",
            method: "GET", authenticated: true
        )
        request.timeoutInterval = 3600
        let (temporaryURL, response) = try await session.download(for: request)
        try validate(response)

        let documents = try FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let library = documents.appendingPathComponent("TrollStoreLibrary", isDirectory: true)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)

        let safeName = URL(fileURLWithPath: fileName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let baseName = safeName.isEmpty ? "cloud-download" : safeName
        var destination = library.appendingPathComponent(baseName)
        if FileManager.default.fileExists(atPath: destination.path) {
            let name = destination.deletingPathExtension().lastPathComponent
            let ext = destination.pathExtension
            var index = 2
            repeat {
                let candidate = ext.isEmpty ? "\(name) (\(index))" : "\(name) (\(index)).\(ext)"
                destination = library.appendingPathComponent(candidate)
                index += 1
            } while FileManager.default.fileExists(atPath: destination.path)
        }
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    func deleteFile(base: String, fileID: String) async throws {
        struct Success: Decodable { let ok: Bool }
        let _: Success = try await send(
            base: base, path: "/api/cloud/files/\(fileID)", method: "DELETE", body: nil
        )
    }

    private func send<T: Decodable>(
        base: String, path: String, method: String, body: Data?, authenticated: Bool = true
    ) async throws -> T {
        var request = try makeRequest(base: base, path: path, method: method, authenticated: authenticated)
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        try validate(response, data: data)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    private func makeRequest(base: String, path: String, method: String, authenticated: Bool) throws -> URLRequest {
        guard let root = URL(string: base.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = root.scheme?.lowercased(),
              scheme == "https" || (scheme == "http" && (root.host == "localhost" || root.host == "127.0.0.1")),
              let url = URL(string: path, relativeTo: root)?.absoluteURL else {
            throw NSError(domain: "TrollStoreAPI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Máy chủ phải dùng HTTPS (HTTP chỉ cho localhost)."])
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authenticated {
            guard let token = TokenVault.read() else {
                throw NSError(domain: "TrollStoreAPI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Bạn cần đăng nhập trước."])
            }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func validate(_ response: URLResponse, data: Data? = nil) throws {
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "TrollStoreAPI", code: 3, userInfo: [NSLocalizedDescriptionKey: "Phản hồi máy chủ không hợp lệ."])
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { TokenVault.clear(); isAuthenticated = false }
            let message = data.flatMap { try? JSONDecoder().decode(APIErrorResponse.self, from: $0).error }
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw NSError(domain: "TrollStoreAPI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }
}

private enum UTTypeHelper {
    static func mimeType(for extensionName: String) -> String {
        switch extensionName.lowercased() {
        case "ipa", "tipa": return "application/octet-stream"
        case "zip": return "application/zip"
        case "tar": return "application/x-tar"
        case "gz": return "application/gzip"
        default: return "application/octet-stream"
        }
    }
}
