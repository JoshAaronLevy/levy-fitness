import Foundation
import Security

struct BackupProfile: Codable, Equatable {
  struct Dial: Codable, Equatable {
    let lightest: Int
    let heaviest: Int
  }

  let schemaVersion: Int
  let ownedEquipment: Set<Equipment>
  let studyEquipment: Set<Equipment>
  let progressionTimeZoneID: String
  let dial: Dial?
}

struct BackupWorkout: Codable {
  let id: UUID
  let revision: Int
  let document: LoggedWorkout
}

struct WorkoutBackupPage: Decodable {
  struct Item: Decodable {
    let id: UUID
    let revision: Int
  }

  let items: [Item]
  let nextCursor: String?
}

struct BackupProfileRecord: Decodable {
  let revision: Int
  let document: BackupProfile
}

enum BackupError: LocalizedError {
  case invalidURL, missingToken, keychain, unauthorized, conflict, unavailable, invalidResponse
  case profileChangedDuringRestore

  var errorDescription: String? {
    switch self {
    case .invalidURL: "Enter the HTTPS address of your Render service."
    case .missingToken: "Enter the personal backup token from Render."
    case .keychain: "The iPhone Keychain couldn’t access the backup token."
    case .unauthorized: "Render rejected the backup token. Update it in Backup settings."
    case .conflict: "A different or newer revision is on Render. Check History and Backup settings."
    case .unavailable:
      "Backup couldn’t reach Render or Neon. Try Sync now when the service is available."
    case .invalidResponse:
      "The backup service rejected a record or returned an unsupported response."
    case .profileChangedDuringRestore:
      "Equipment settings changed during restore. Try restoring again from Backup."
    }
  }
}

struct BackupClient {
  private struct WorkoutUpload: Encodable {
    let revision: Int
    let document: LoggedWorkout
  }

  private struct ProfileUpload: Encodable {
    let baseRevision: Int
    let document: BackupProfile
  }

  private struct Acknowledgment: Decodable {
    let revision: Int
  }

  let baseURL: URL
  let token: String

  private static let session: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 90
    configuration.timeoutIntervalForResource = 100
    configuration.urlCache = nil
    return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
  }()

  func workoutPage(cursor: String? = nil) async throws -> WorkoutBackupPage {
    let query = cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []
    let data = try await request("v1/workouts", query: query)
    return try decode(WorkoutBackupPage.self, data: data)
  }

  func workout(id: UUID) async throws -> BackupWorkout {
    let data = try await request("v1/workouts/\(id.uuidString)")
    let workout = try decode(BackupWorkout.self, data: data)
    guard workout.id == id else { throw BackupError.invalidResponse }
    return workout
  }

  func upload(_ workout: BackupWorkout) async throws -> Int {
    let body = try JSONEncoder().encode(
      WorkoutUpload(revision: workout.revision, document: workout.document))
    let data = try await request("v1/workouts/\(workout.id.uuidString)", method: "PUT", body: body)
    let acknowledgment = try decode(Acknowledgment.self, data: data)
    guard acknowledgment.revision == workout.revision else { throw BackupError.invalidResponse }
    return acknowledgment.revision
  }

  func exportWorkout(id: UUID, revision: Int) async throws -> Data {
    let path = "v1/workouts/\(id.uuidString)/exports/\(revision)"
    _ = try await request(path, method: "PUT")
    let data = try await request(path)
    let workout = try decode(BackupWorkout.self, data: data)
    guard workout.id == id, workout.revision == revision else { throw BackupError.invalidResponse }
    return data
  }

  func profile() async throws -> BackupProfileRecord? {
    let data = try await request("v1/profile", missingIsEmpty: true)
    if data.isEmpty { return nil }
    let record = try decode(BackupProfileRecord.self, data: data)
    guard record.revision > 0, record.document.schemaVersion == 1 else {
      throw BackupError.invalidResponse
    }
    return record
  }

  func uploadProfile(_ profile: BackupProfile, baseRevision: Int) async throws -> Int {
    let body = try JSONEncoder().encode(
      ProfileUpload(baseRevision: baseRevision, document: profile))
    let data = try await request("v1/profile", method: "PUT", body: body)
    let acknowledgment = try decode(Acknowledgment.self, data: data)
    guard acknowledgment.revision > 0 else { throw BackupError.invalidResponse }
    return acknowledgment.revision
  }

  private func request(
    _ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
    missingIsEmpty: Bool = false
  ) async throws -> Data {
    let endpoint = baseURL.appending(path: path)
    guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
      throw BackupError.invalidURL
    }
    if !query.isEmpty { components.queryItems = query }
    guard let url = components.url else { throw BackupError.invalidURL }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await Self.session.data(for: request)
    } catch {
      throw BackupError.unavailable
    }
    guard let response = response as? HTTPURLResponse else { throw BackupError.invalidResponse }
    switch response.statusCode {
    case 200...299: return data
    case 401, 403: throw BackupError.unauthorized
    case 404 where missingIsEmpty: return Data()
    case 409: throw BackupError.conflict
    case 500...599: throw BackupError.unavailable
    default: throw BackupError.invalidResponse
    }
  }

  private func decode<T: Decodable>(_ type: T.Type, data: Data) throws -> T {
    do {
      return try JSONDecoder().decode(type, from: data)
    } catch {
      throw BackupError.invalidResponse
    }
  }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

enum BackupKeychain {
  static func token() throws -> String? {
    var request = query
    request[kSecReturnData as String] = true
    request[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data,
      let token = String(data: data, encoding: .utf8)
    else { throw BackupError.keychain }
    return token
  }

  static func save(_ token: String) throws {
    let data = Data(token.utf8)
    let attributes = [kSecValueData as String: data]
    let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    if status == errSecSuccess { return }
    guard status == errSecItemNotFound else { throw BackupError.keychain }

    var item = query
    item[kSecValueData as String] = data
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw BackupError.keychain }
  }

  static func remove() throws {
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw BackupError.keychain
    }
  }

  private static var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.joshlevy.levyfitness.backup",
      kSecAttrAccount as String: "render-token",
    ]
  }
}
