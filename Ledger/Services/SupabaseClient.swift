import Foundation

struct SupabaseSession: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: UUID
    let phone: String?

    var isExpired: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

enum SupabaseError: LocalizedError {
    case message(String)
    case notAuthenticated
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .notAuthenticated: return "Please sign in again."
        case .invalidResponse: return "Unexpected server response."
        }
    }
}

/// Zero-dependency async client for Supabase Auth, PostgREST, and Storage.
/// Works seamlessly with Supabase's `sb_publishable_...` keys and legacy JWT anon keys.
final class SupabaseClient {
    static let shared = SupabaseClient()

    private let sessionKey = "supabase.auth.session"
    private let urlSession = URLSession.shared

    private(set) var currentSession: SupabaseSession? {
        didSet {
            if let currentSession, let data = try? JSONEncoder().encode(currentSession) {
                KeychainHelper.save(data, account: sessionKey)
            } else {
                KeychainHelper.delete(account: sessionKey)
            }
        }
    }

    private init() {
        if let data = KeychainHelper.load(account: sessionKey),
           let decoded = try? JSONDecoder().decode(SupabaseSession.self, from: data) {
            self.currentSession = decoded
        }
    }

    var isAuthenticated: Bool {
        currentSession != nil
    }

    // MARK: - Phone OTP Auth

    func sendPhoneOTP(phone: String) async throws {
        let url = SupabaseConfig.projectURL.appendingPathComponent("auth/v1/otp")
        var request = makeBaseRequest(url: url, method: "POST", bearerToken: nil)
        request.httpBody = try JSONEncoder().encode(["phone": phone])

        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)
    }

    @discardableResult
    func verifyPhoneOTP(phone: String, token: String) async throws -> SupabaseSession {
        let url = SupabaseConfig.projectURL.appendingPathComponent("auth/v1/verify")
        var request = makeBaseRequest(url: url, method: "POST", bearerToken: nil)
        let body: [String: String] = [
            "phone": phone,
            "token": token,
            "type": "sms",
        ]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)

        let authSession = try decodeAuthResponse(data)
        self.currentSession = authSession
        return authSession
    }

    func signOut() async {
        if let token = currentSession?.accessToken {
            let url = SupabaseConfig.projectURL.appendingPathComponent("auth/v1/logout")
            let request = makeBaseRequest(url: url, method: "POST", bearerToken: token)
            _ = try? await urlSession.data(for: request)
        }
        currentSession = nil
    }

    func validSession() async throws -> SupabaseSession {
        guard let session = currentSession else {
            throw SupabaseError.notAuthenticated
        }
        if !session.isExpired {
            return session
        }

        // Refresh expired access token silently
        var components = URLComponents(
            url: SupabaseConfig.projectURL.appendingPathComponent("auth/v1/token"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]

        var request = makeBaseRequest(url: components.url!, method: "POST", bearerToken: nil)
        request.httpBody = try JSONEncoder().encode(["refresh_token": session.refreshToken])

        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)

        let refreshed = try decodeAuthResponse(data)
        self.currentSession = refreshed
        return refreshed
    }

    // MARK: - PostgREST Helpers

    func get<T: Decodable>(
        table: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> T {
        let session = try await validSession()
        var components = URLComponents(
            url: SupabaseConfig.projectURL.appendingPathComponent("rest/v1/\(table)"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = queryItems.isEmpty ? nil : queryItems

        let request = makeBaseRequest(url: components.url!, method: "GET", bearerToken: session.accessToken)
        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)
        return try makeDecoder().decode(T.self, from: data)
    }

    func upsert<T: Encodable>(table: String, rows: [T], onConflict: String = "id") async throws {
        guard !rows.isEmpty else { return }
        let session = try await validSession()
        var components = URLComponents(
            url: SupabaseConfig.projectURL.appendingPathComponent("rest/v1/\(table)"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "on_conflict", value: onConflict)]

        var request = makeBaseRequest(url: components.url!, method: "POST", bearerToken: session.accessToken)
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try makeEncoder().encode(rows)

        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)
    }

    func delete(table: String, id: UUID) async throws {
        let session = try await validSession()
        var components = URLComponents(
            url: SupabaseConfig.projectURL.appendingPathComponent("rest/v1/\(table)"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")]

        let request = makeBaseRequest(url: components.url!, method: "DELETE", bearerToken: session.accessToken)
        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)
    }

    // MARK: - Storage Helpers (Receipt Photos)

    func uploadReceipt(expenseID: UUID, data: Data) async throws -> String {
        let session = try await validSession()
        let path = "\(session.userID.uuidString)/\(expenseID.uuidString).jpg"
        let url = SupabaseConfig.projectURL.appendingPathComponent("storage/v1/object/\(SupabaseConfig.receiptsBucket)/\(path)")

        var request = makeBaseRequest(url: url, method: "POST", bearerToken: session.accessToken)
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.httpBody = data

        let (respData, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: respData)
        return path
    }

    func downloadReceipt(path: String) async throws -> Data {
        let session = try await validSession()
        let url = SupabaseConfig.projectURL.appendingPathComponent("storage/v1/object/\(SupabaseConfig.receiptsBucket)/\(path)")

        let request = makeBaseRequest(url: url, method: "GET", bearerToken: session.accessToken)
        let (data, response) = try await urlSession.data(for: request)
        try validateHTTP(response: response, data: data)
        return data
    }

    // MARK: - Private Utilities

    private func makeBaseRequest(url: URL, method: String, bearerToken: String?) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(SupabaseConfig.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearerToken {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func validateHTTP(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw SupabaseError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let msg = json["msg"] as? String { throw SupabaseError.message(msg) }
                if let msg = json["message"] as? String { throw SupabaseError.message(msg) }
                if let msg = json["error_description"] as? String { throw SupabaseError.message(msg) }
                if let msg = json["error"] as? String { throw SupabaseError.message(msg) }
            }
            throw SupabaseError.message("Request failed (\(http.statusCode)).")
        }
    }

    private func decodeAuthResponse(_ data: Data) throws -> SupabaseSession {
        struct AuthDTO: Decodable {
            let access_token: String
            let refresh_token: String
            let expires_in: Int
            let user: UserDTO
            struct UserDTO: Decodable {
                let id: UUID
                let phone: String?
            }
        }
        let dto = try JSONDecoder().decode(AuthDTO.self, from: data)
        return SupabaseSession(
            accessToken: dto.access_token,
            refreshToken: dto.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(dto.expires_in)),
            userID: dto.user.id,
            phone: dto.user.phone
        )
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            let isoFrac = ISO8601DateFormatter()
            isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = isoFrac.date(from: string) { return date }
            let iso = ISO8601DateFormatter()
            if let date = iso.date(from: string) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(string)")
        }
        return decoder
    }
}
