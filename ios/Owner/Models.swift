import Foundation

struct Universe: Decodable {
  let companies: [Stock]
  let total: Int
}
struct Stock: Decodable, Identifiable {
  let ticker, name: String
  let exchange, sector, dossier_status: String?
  var id: String { ticker }
}
struct Research: Decodable {
  let claims: [Claim]
  let facts: [Fact]
  let sourceCount: Int
}
struct Claim: Decodable, Identifiable {
  let id: Int
  let section, claim, claimType: String
  let sourceTitle, sourceUrl, evidenceDate: String?
}
struct Fact: Decodable, Identifiable {
  let id: Int
  let label, unit, periodEnd, form: String
  let value: Double
  let sourceUrl: String?
}
struct People: Decodable { let contributors: [Contributor] }
struct Contributor: Decodable, Identifiable {
  let username, level: String
  var id: String { username }
}
struct Member: Decodable {
  struct Profile: Decodable {
    let username: String
    let displayName, bio, investmentStyle: String?
  }
  let profile: Profile
  let followerCount, followingCount: Int
  let isFollowing, isOwnProfile: Bool
}
struct Account: Decodable {
  struct Profile: Decodable { let username: String? }
  let profile: Profile
}
struct Feed: Decodable { let publications: [Post] }
struct Post: Decodable, Identifiable {
  let id: Int
  let title, authorUsername, visibility, status, editorialStatus: String
  let body, summary, positionDisclosure, conflictDisclosure: String?
  let tickers: [String]
}
struct Mailbox: Decodable { let messages: [Message] }
struct Message: Decodable, Identifiable {
  struct Person: Decodable { let username: String }
  let id: Int
  let subject, body, direction, createdAt, visibility: String
  let sender, recipient: Person
  let readAt: String?
  var peer: String { direction == "sent" ? recipient.username : sender.username }
}
struct Portfolio: Decodable { let positions: [Position] }
struct Position: Decodable, Identifiable {
  struct Quote: Decodable { let asOf, sourceLabel, sourceUrl: String? }
  let id: Int
  let ticker, companyName: String
  let shares, averageCost, marketValue: Double?
  let quote: Quote?
}
struct Showcase: Encodable {
  enum Audience: String, Encodable {
    case followers
    case everyone = "public"
  }
  let tickers: [String]
  let title, body, conflictDisclosure: String
  let visibility: Audience
  let submitForReview = true
  let positionDisclosure = "I hold the selected securities. This is a self-reported snapshot."
}

extension String {
  var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var handle: String { clean.trimmingCharacters(in: CharacterSet(charactersIn: "@")) }
  var validHandle: Bool { range(of: "^[A-Za-z0-9_]{3,24}$", options: .regularExpression) != nil }
  var source: URL? {
    guard let url = URL(string: self), url.scheme == "https", url.host != nil else { return nil }
    return url
  }
}
let site = URL(string: "https://learnwhatyouown.com")!
func companyURL(_ ticker: String) -> URL {
  site.appending(path: "company").appending(
    component: ticker.lowercased().replacingOccurrences(of: ".", with: "-"))
}
struct Problem: LocalizedError {
  let reason: String
  var errorDescription: String? { reason }
  init(_ reason: String) { self.reason = reason }
}

struct API {
  static let session = URLSession(configuration: .ephemeral)
  let token: String?
  init(_ token: String? = nil) { self.token = token }

  func request(_ path: String, _ query: [String: String] = [:]) -> URLRequest {
    let url = site.appending(path: "api/" + path).appending(
      queryItems: query.map { URLQueryItem(name: $0.key, value: $0.value) })
    var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
    if let token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
    return req
  }

  static func send(_ req: URLRequest) async throws -> Data {
    let (data, response) = try await session.data(for: req)
    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
      let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      throw Problem(
        (info?["msg"] as? String) ?? (info?["error"] as? String)
          ?? "Service unavailable. Please try again.")
    }
    return data
  }

  func get<T: Decodable>(_ path: String, _ query: [String: String] = [:]) async throws -> T {
    let data = try await Self.send(request(path, query))
    return try JSONDecoder().decode(T.self, from: data)
  }

  func change<T: Encodable>(_ path: String, _ body: T, method: String = "POST") async throws {
    guard token != nil else { throw Problem("Sign in to continue.") }
    var req = request(path)
    req.httpMethod = method
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try JSONEncoder().encode(body)
    _ = try await Self.send(req)
  }

  struct Login: Decodable {
    let access_token: String
    let expires_in: Int
  }
  static func login(email: String, password: String) async throws -> Login {
    struct Config: Decodable { let url, publishableKey: String }
    let config: Config = try await API().get("auth/config")
    guard config.url == "https://fxmdunpolhqponfchwsz.supabase.co" else {
      throw Problem("Unexpected sign-in service.")
    }
    var req = URLRequest(url: URL(string: config.url + "/auth/v1/token?grant_type=password")!)
    req.httpMethod = "POST"
    req.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try JSONEncoder().encode(["email": email.clean, "password": password])
    return try JSONDecoder().decode(Login.self, from: try await send(req))
  }
}
