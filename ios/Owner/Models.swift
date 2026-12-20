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
  let metricKey, fiscalPeriod, periodStart, filedAt: String?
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
    let displayName, bio, investmentStyle, timeHorizon, credential, websiteUrl, linkedinUrl: String?
    let expertiseAreas: [String]
  }
  struct Person: Decodable {
    let username, display_name: String?
  }
  struct Activity: Decodable {
    let approvedContributions, companiesCovered, publishedCorrections: Int
    let expertise: [String]
  }
  struct Correction: Decodable, Identifiable {
    let id: Int
    let summary, createdAt: String
    let sourceUrl: String?
  }
  let profile: Profile
  let researchActivity: Activity
  let corrections: [Correction]
  let followers, following: [Person]
  let followerCount, followingCount: Int
  let isFollowing, isOwnProfile: Bool
}
struct Account: Decodable {
  struct Profile: Decodable {
    let username, display_name, bio, investment_style, time_horizon, expertise_areas: String?
  }
  let profile: Profile
}
struct PublicEdit: Encodable {
  let username: String
  var displayName, bio, investmentStyle, timeHorizon, expertiseAreas: String
  init(_ profile: Account.Profile) {
    username = profile.username ?? ""
    displayName = profile.display_name ?? ""
    bio = profile.bio ?? ""
    investmentStyle = profile.investment_style ?? ""
    timeHorizon = profile.time_horizon ?? ""
    expertiseAreas = profile.expertise_areas ?? ""
  }
  var problem: String? {
    if !username.validHandle { return "Complete your username on the website first." }
    for (title, value, limit) in [
      ("Display name", displayName, 80), ("Biography", bio, 500),
      ("Investment style", investmentStyle, 160), ("Time horizon", timeHorizon, 80),
      ("Expertise", expertiseAreas, 240),
    ] {
      if value.utf16.count > limit { return "\(title) must be at most \(limit) characters." }
    }
    return nil
  }
}
struct Feed: Decodable {
  let publications: [Post]
  func discover(signedIn: Bool, author: String?, showcases: Bool, interests: Set<String>) -> [Post]
  {
    let eligible = publications.filter { post in
      post.published && (signedIn || post.visibility == "public")
        && (author == nil || post.authorUsername.lowercased() == author?.lowercased())
        && (!showcases || post.isShowcase)
    }
    guard !interests.isEmpty else { return eligible }
    return eligible.sorted { $0.matches(interests).count > $1.matches(interests).count }
  }
}
struct Post: Decodable, Identifiable {
  let id: Int
  let title, authorUsername, visibility, status, editorialStatus: String
  let body, summary, positionDisclosure, conflictDisclosure: String?
  let tickers: [String]
  let bullCase, bearCase, risks, catalysts, valuation: String?
  let citations: [Citation]?
  let bookmarked: Bool?
  var isShowcase: Bool { positionDisclosure == Showcase.disclosure }
  func matches(_ interests: Set<String>) -> [String] {
    tickers.filter { interests.contains($0) }
  }
  var published: Bool {
    status == "published" && editorialStatus == "approved"
      && ["public", "followers", "selected"].contains(visibility)
  }
  var editable: Bool {
    status == "draft" && editorialStatus == "not_submitted" && visibility == "private"
      && tickers.count == 1
  }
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
  let positionDisclosure = Showcase.disclosure
  static let disclosure = "I hold the selected securities. This is a self-reported snapshot."
}

extension String {
  var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var handle: String { clean.trimmingCharacters(in: CharacterSet(charactersIn: "@")) }
  var validHandle: Bool { range(of: "^[A-Za-z0-9_]{3,24}$", options: .regularExpression) != nil }
  var source: URL? {
    guard let url = URL(string: self), url.scheme == "https", url.host?.isEmpty == false,
      url.user == nil, url.password == nil
    else { return nil }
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
      if req.url?.path == "/auth/v1/token", req.url?.query == "grant_type=refresh_token",
        let status = (response as? HTTPURLResponse)?.statusCode, [400, 401, 403].contains(status)
      {
        throw SessionError.invalid
      }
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
    let access_token, refresh_token: String
    let expires_in: Int
  }
  static func login(email: String, password: String) async throws -> Login {
    try await exchange("password", ["email": email.clean, "password": password])
  }
  static func refresh(_ token: String) async throws -> Login {
    try await exchange("refresh_token", ["refresh_token": token])
  }
  static func exchange(_ grant: String, _ fields: [String: String]) async throws -> Login {
    struct Config: Decodable { let url, publishableKey: String }
    let config: Config = try await API().get("auth/config")
    guard config.url == "https://fxmdunpolhqponfchwsz.supabase.co" else {
      throw Problem("Unexpected sign-in service.")
    }
    var req = URLRequest(url: URL(string: config.url + "/auth/v1/token?grant_type=" + grant)!)
    req.httpMethod = "POST"
    req.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try JSONEncoder().encode(fields)
    return try JSONDecoder().decode(Login.self, from: try await send(req))
  }
}

struct Citation: Codable, Hashable {
  let title, url, date, excerpt: String?
  var link: URL? { url?.source }
}

struct StudyMetric: Identifiable {
  let id: String
  let title: String
  let definition: String
  let prompt: String
  let facts: [Fact]

  static func series(_ input: [Fact]) -> [StudyMetric] {
    let topics = [
      (
        "revenue", "Revenue",
        "Sales before expenses. Check whether growth came from higher prices, more units sold or acquisitions.",
        "Could customers switch if the company raised prices?"
      ),
      (
        "gross_profit", "Gross profit",
        "Sales less the direct cost of what was sold. Gross profit can rise even when the company keeps less of each sales dollar.",
        "Did gross profit grow faster than sales? Check gross margin in the annual report."
      ),
      (
        "eps_diluted", "Diluted earnings per share",
        "Earnings allocated to each share after accounting for potential dilution. A falling share count can lift this figure even with flat earnings.",
        "Compare net income and the diluted share count. Which explains the change?"
      ),
      (
        "operating_cash_flow", "Operating cash flow",
        "Cash generated or used by operations. Collection and supplier payment timing can move this figure.",
        "How much came from temporary changes in working capital?"
      ),
      (
        "capital_expenditures", "Capital spending",
        "Money spent on long-lived assets. A spending increase can fund growth or simply maintain existing operations.",
        "What evidence would distinguish expansion from maintenance?"
      ),
      (
        "net_income", "Net income",
        "The profit or loss after expenses and taxes. One-time items can distort a comparison.",
        "Which costs or gains are unlikely to repeat next year?"
      ),
    ]
    return topics.compactMap { key, title, definition, prompt in
      let annual = input.filter {
        $0.metricKey == key && $0.fiscalPeriod == "FY"
          && ["10-K", "10-K/A", "20-F", "20-F/A"].contains($0.form)
          && $0.sourceUrl?.source != nil && $0.value.isFinite && $0.fullYear
      }.sorted { a, b in
        a.periodEnd == b.periodEnd
          ? (a.filedAt ?? "") > (b.filedAt ?? "") : a.periodEnd > b.periodEnd
      }
      guard let first = annual.first else { return nil }
      var seen = Set<String>()
      let rows = annual.filter { $0.unit == first.unit && seen.insert($0.periodEnd).inserted }
      return StudyMetric(
        id: key, title: title, definition: definition, prompt: prompt,
        facts: Array(rows.prefix(5).reversed()))
    }
  }

  enum Direction: String, CaseIterable {
    case up = "Higher"
    case same = "Unchanged"
    case down = "Lower"
  }
  var direction: Direction? {
    guard facts.count >= 2, let last = facts.last else { return nil }
    let prior = facts[facts.count - 2]
    return last.value > prior.value ? .up : (last.value < prior.value ? .down : .same)
  }
}

extension Fact {
  var fullYear: Bool {
    guard let start = periodStart else { return false }
    let format = Date.ISO8601FormatStyle().year().month().day()
    guard let a = try? format.parse(start), let b = try? format.parse(periodEnd) else {
      return false
    }
    return (350...375).contains(Int(b.timeIntervalSince(a) / 86400) + 1)
  }
  var amount: String {
    value.formatted(.number.precision(.fractionLength(0...6))) + " " + unit
  }
  var citation: Citation {
    Citation(
      title: "\(form) · \(label) · \(periodEnd)", url: sourceUrl, date: filedAt, excerpt: amount)
  }
}

struct ThesisDraft: Encodable {
  let id: Int?
  let tickers: [String]
  var title = "", body = "", bullCase = "", bearCase = "", risks = "", valuation = ""
  var positionDisclosure = "", conflictDisclosure = ""
  var citations: [Citation]
  var visibility = "private" {
    didSet { submitForReview = visibility != "private" }
  }
  private(set) var submitForReview = false
  init(ticker: String, sources: [Citation]) {
    id = nil
    tickers = [ticker]
    citations = sources
  }
  init(post: Post) {
    id = post.id
    tickers = post.tickers
    title = post.title
    body = post.body ?? ""
    bullCase = post.bullCase ?? ""
    bearCase = post.bearCase ?? ""
    risks = post.risks ?? ""
    valuation = post.valuation ?? ""
    citations = post.citations ?? []
    positionDisclosure = post.positionDisclosure ?? ""
    conflictDisclosure = post.conflictDisclosure ?? ""
  }
  var problem: String? {
    guard (3...180).contains(title.clean.count) else {
      return "Give the thesis a title of 3–180 characters."
    }
    guard body.count <= 60000,
      [bullCase, bearCase, risks, valuation].allSatisfy({ $0.count <= 12000 }),
      [positionDisclosure, conflictDisclosure].allSatisfy({ $0.count <= 1000 })
    else { return "Shorten the text before saving." }
    guard submitForReview else { return nil }
    guard ["followers", "public"].contains(visibility) else { return "Choose an audience." }
    guard [body, bullCase, bearCase, risks, valuation].allSatisfy({ !$0.clean.isEmpty }) else {
      return "Complete the business, bull, bear, valuation and disproof sections before review."
    }
    guard
      !citations.isEmpty
        && citations.allSatisfy({ $0.link != nil && !($0.title ?? "").clean.isEmpty })
    else { return "Include a named HTTPS source." }
    guard !positionDisclosure.clean.isEmpty && !conflictDisclosure.clean.isEmpty else {
      return "Disclose positions and conflicts, including if you have none."
    }
    return nil
  }
}

struct ThreadResponse: Decodable {
  struct Comment: Decodable, Identifiable {
    let id: Int
    let author_username, body, created_at: String
  }
  let publication: Post
  let comments: [Comment]
}

struct PublicationBookmark: Encodable {
  let action = "bookmark"
  let publicationId: Int
  let bookmarked: Bool
}
struct PublicationComment: Encodable {
  let action = "comment"
  let publicationId: Int
  let body: String
}

enum SessionError: Error { case invalid }
struct Alerts: Decodable {
  struct Notice: Decodable, Identifiable {
    let id: Int
    let title, detail, createdAt: String
    let readAt: String?
  }
  let notifications: [Notice]
  let unread: Int
}
struct ReadNotice: Encodable {
  let id: Int?
  var action: String { id == nil ? "read_all" : "read" }
  func encode(to encoder: Encoder) throws {
    enum Key: String, CodingKey { case id, action }
    var fields = encoder.container(keyedBy: Key.self)
    try fields.encodeIfPresent(id, forKey: .id)
    try fields.encode(action, forKey: .action)
  }
}
struct LessonMarker: Encodable {
  let ticker: String
  let noteType = "task"
  let title: String
  let body: String
  let tags: [String]
  init(ticker: String, index: Int, lesson: String) {
    self.ticker = ticker
    title = "Study " + ticker + " · " + lesson
    body =
      "Resume at lesson \(index+1) of 4. Open \(ticker) in Research and choose Study the business."
    tags = ["lwyo-study", "lesson-\(index+1)"]
  }
}
struct StudyNotes: Decodable {
  struct Notebook: Decodable {
    let id: Int
    let ticker: String?
  }
  struct Note: Decodable {
    let notebookId: Int?
    let tags: [String]
    let status, updatedAt: String
  }
  let notebooks: [Notebook]
  let notes: [Note]
  func checkpoint(_ ticker: String) -> Int? {
    guard let id = notebooks.first(where: { $0.ticker == ticker })?.id else { return nil }
    return notes.filter {
      $0.notebookId == id && $0.status == "active" && $0.tags.contains("lwyo-study")
    }.sorted { $0.updatedAt > $1.updatedAt }.compactMap { note in
      (0..<4).first { note.tags.contains("lesson-\($0+1)") }
    }.first
  }
}

struct DeletionStatus: Decodable {
  struct Request: Decodable { let status: String }
  let request: Request?
  var pending: Bool { request?.status == "requested" }
}
