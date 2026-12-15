import Foundation

@main struct Contracts {
  static func main() async throws {
    let client = API()
    let decoder = JSONDecoder()
    let stocks: Universe = try await client.get("universe", ["q": "AAPL"])
    precondition(stocks.companies.first?.ticker == "AAPL")
    let research: Research = try await client.get("research", ["ticker": "AAPL"])
    precondition(research.claims.contains { $0.sourceUrl?.source != nil })
    precondition(research.facts.contains { $0.sourceUrl?.source != nil })
    let people: People = try await client.get("contributors")
    if let first = people.contributors.first {
      let profile: Member = try await client.get("members/" + first.username)
      precondition(profile.profile.username == first.username)
    }
    let feed: Feed = try await client.get("publications")
    precondition(
      feed.publications.allSatisfy { $0.status == "published" && $0.visibility == "public" })
    let mailbox = try decoder.decode(
      Mailbox.self,
      from: Data(
        #"{"messages":[{"id":4,"subject":"Test","body":"Hello","visibility":"private","createdAt":"2026-01-01","direction":"received","sender":{"username":"reader"},"recipient":{"username":"author"}}]}"#
          .utf8))
    precondition(mailbox.messages.first?.peer == "reader")
    let portfolio = try decoder.decode(
      Portfolio.self,
      from: Data(
        #"{"positions":[{"id":1,"ticker":"TEST","companyName":"Test","shares":42,"averageCost":12,"marketValue":null,"notes":"secret","accountLabel":"private"}]}"#
          .utf8))
    let post = Showcase(
      tickers: portfolio.positions.map(\.ticker), title: "Test", body: "Example",
      conflictDisclosure: "None", visibility: .followers)
    let fields =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(post)) as! [String: Any]
    precondition(
      Set(fields.keys) == [
        "tickers", "title", "body", "positionDisclosure", "conflictDisclosure", "visibility",
        "submitForReview",
      ])
    precondition(
      fields["submitForReview"] as? Bool == true && fields["visibility"] as? String == "followers")
    precondition(API().request("portfolio").value(forHTTPHeaderField: "Authorization") == nil)
    precondition(
      API("test").request("portfolio").value(forHTTPHeaderField: "Authorization") == "Bearer test")
    precondition("https://www.sec.gov".source != nil && "javascript:test".source == nil)
    precondition(!"../user".validHandle && "@reader".handle.validHandle)
    print("Passed public API, member profile, inbox, portfolio privacy and URL checks.")
  }
}
