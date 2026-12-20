import Foundation

@main struct Contracts {
  static func main() async throws {
    let client = API()
    let decoder = JSONDecoder()
    for (json, pending) in [
      (#"{"request":null}"#, false),
      (#"{"request":{"status":"requested"}}"#, true),
      (#"{"request":{"status":"cancelled"}}"#, false)
    ] {
      let state = try decoder.decode(DeletionStatus.self, from: Data(json.utf8))
      precondition(state.pending == pending)
    }
    let login = try decoder.decode(
      API.Login.self,
      from: Data(#"{"access_token":"temporary","refresh_token":"rotated","expires_in":3600}"#.utf8))
    precondition(login.refresh_token == "rotated")
    let alerts = try decoder.decode(
      Alerts.self,
      from: Data(
        #"{"notifications":[{"id":14,"title":"Test","detail":"Notice","readAt":null,"createdAt":"2026-01-01"}],"unread":1}"#
          .utf8))
    precondition(alerts.unread == 1 && alerts.notifications.first?.id == 14)
    let mark =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(ReadNotice(id: nil)))
      as! [String: String]
    precondition(mark == ["action": "read_all"])
    let marker = LessonMarker(ticker: "TEST", index: 1, lesson: "Numbers")
    precondition(marker.tags == ["lwyo-study", "lesson-2"])
    let notes = try decoder.decode(
      StudyNotes.self,
      from: Data(
        #"{"notebooks":[{"id":2,"ticker":"TEST"}],"notes":[{"notebookId":2,"tags":["lwyo-study","lesson-2"],"status":"active","updatedAt":"2026-01-01"},{"notebookId":2,"tags":["lwyo-study","lesson-3"],"status":"archived","updatedAt":"2026-01-02"},{"notebookId":2,"tags":["lwyo-study","lesson-5"],"status":"active","updatedAt":"2026-01-03"}]}"#
          .utf8))
    precondition(notes.checkpoint("TEST") == 1 && notes.checkpoint("OTHER") == nil)
    print("Passed session, notification and private lesson checks.")
    let stocks: Universe = try await client.get("universe", ["q": "AAPL"])
    precondition(stocks.companies.first?.ticker == "AAPL")
    let research: Research = try await client.get("research", ["ticker": "AAPL"])
    precondition(research.claims.contains { $0.sourceUrl?.source != nil })
    precondition(research.facts.contains { $0.sourceUrl?.source != nil })
    let metrics = StudyMetric.series(research.facts)
    guard let metric = metrics.first(where: { $0.direction != nil }), let newest = metric.facts.last
    else {
      throw Problem("No comparable annual series in the public filing response.")
    }
    precondition(
      metric.facts.count <= 5 && metric.facts.allSatisfy { $0.fullYear && $0.unit == newest.unit })
    let dates = metric.facts.map(\.periodEnd)
    precondition(dates == dates.sorted() && Set(dates).count == dates.count)
    let duplicate = Fact(
      id: -1, label: newest.label, unit: newest.unit, periodEnd: newest.periodEnd,
      form: newest.form, metricKey: newest.metricKey, fiscalPeriod: "FY",
      periodStart: newest.periodStart, filedAt: "1900-01-01", value: newest.value,
      sourceUrl: newest.sourceUrl)
    let quarter = Fact(
      id: -2, label: newest.label, unit: newest.unit, periodEnd: newest.periodEnd, form: "10-Q",
      metricKey: newest.metricKey, fiscalPeriod: "Q4", periodStart: newest.periodStart,
      filedAt: newest.filedAt, value: newest.value, sourceUrl: newest.sourceUrl)
    precondition(StudyMetric.series([quarter]).isEmpty)
    let single = StudyMetric.series([duplicate, newest, quarter]).first
    precondition(single?.facts.map(\.id) == [newest.id] && single?.direction == nil)
    var draft = ThesisDraft(ticker: "AAPL", sources: [])
    draft.title = "A study"
    precondition(draft.problem == nil && !draft.submitForReview)
    draft.visibility = "followers"
    precondition(draft.problem != nil)
    draft.body = "Business"
    draft.bullCase = "Upside"
    draft.bearCase = "Downside"
    draft.valuation = "Assumptions"
    draft.risks = "Disproof"
    precondition(draft.problem != nil)
    draft.citations = [newest.citation]
    precondition(draft.problem != nil)
    draft.positionDisclosure = "None"
    draft.conflictDisclosure = "None"
    precondition(draft.problem == nil && draft.submitForReview)
    draft.visibility = "private"
    let payload =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as! [String: Any]
    precondition(
      payload["visibility"] as? String == "private" && payload["submitForReview"] as? Bool == false)
    let privatePost = try decoder.decode(
      Post.self,
      from: Data(
        #"{"id":22,"title":"My thesis","authorUsername":"reader","visibility":"private","status":"draft","editorialStatus":"not_submitted","tickers":["TEST"],"citations":[]}"#
          .utf8))
    precondition(!privatePost.published && privatePost.editable)
    let resumed = ThesisDraft(post: privatePost)
    precondition(resumed.id == 22 && resumed.visibility == "private" && !resumed.submitForReview)
    print(
      "Passed sourced annual series, duplicate filing, quarter exclusion, private draft and review checks."
    )
    let discussion = try decoder.decode(
      ThreadResponse.self,
      from: Data(
        #"{"publication":{"id":7,"title":"Member thesis","authorUsername":"author","visibility":"followers","status":"published","editorialStatus":"approved","tickers":["TEST"],"bookmarked":true},"comments":[{"id":3,"author_username":"reader","body":"What would you test?","created_at":"2026-01-01"}]}"#
          .utf8))
    precondition(discussion.publication.published && !discussion.publication.editable)
    precondition(discussion.comments.first?.author_username == "reader")
    let response = PublicationComment(publicationId: discussion.publication.id, body: "A question")
    let comment =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(response)) as! [String: Any]
    precondition(
      Set(comment.keys) == ["publicationId", "body", "action"]
        && comment["action"] as? String == "comment")
    let bookmark = PublicationBookmark(publicationId: discussion.publication.id, bookmarked: false)
    let saved =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(bookmark)) as! [String: Any]
    precondition(saved["bookmarked"] as? Bool == false && saved["action"] as? String == "bookmark")
    precondition("https://user:password@example.org/".source == nil)
    print("Passed discussion, bookmark and citation checks.")
    let account = try decoder.decode(
      Account.self,
      from: Data(
        #"{"profile":{"username":"owner","display_name":"Public","expertise_areas":"Accounting, Energy","role":"admin","credential_summary":"Pending"},"email":"private@example.org"}"#
          .utf8))
    var edit = PublicEdit(account.profile)
    precondition(edit.problem == nil && edit.expertiseAreas == "Accounting, Energy")
    let patch = try JSONSerialization.jsonObject(with: JSONEncoder().encode(edit)) as! [String: Any]
    precondition(
      Set(patch.keys) == [
        "username", "displayName", "bio", "investmentStyle", "timeHorizon", "expertiseAreas",
      ])
    edit.bio = String(repeating: "📚", count: 251)
    precondition(edit.problem != nil)
    func sample(
      _ id: Int, _ visibility: String = "public", _ status: String = "published",
      _ review: String = "approved", snapshot: Bool = false
    ) throws -> Post {
      let values: [String: Any] = [
        "id": id, "title": "Test", "authorUsername": "Author", "visibility": visibility,
        "status": status, "editorialStatus": review, "tickers": [id == 2 ? "MATCH" : "OTHER"],
        "positionDisclosure": snapshot ? Showcase.disclosure : "None",
      ]
      return try decoder.decode(Post.self, from: JSONSerialization.data(withJSONObject: values))
    }
    let examples = try Feed(publications: [
      sample(1), sample(2, snapshot: true), sample(3, "private", snapshot: true),
      sample(4, "public", "draft"), sample(5, "public", "published", "pending"),
      sample(6, "followers"), sample(7, "selected"), sample(8, "public", "withdrawn"),
    ])
    precondition(
      examples.discover(signedIn: false, author: nil, showcases: false, interests: ["MATCH"]).map(
        \.id) == [2, 1])
    precondition(
      examples.discover(signedIn: true, author: "author", showcases: true, interests: []).map(\.id)
        == [2])
    precondition(
      examples.discover(signedIn: true, author: nil, showcases: false, interests: []).map(\.id) == [
        1, 2, 6, 7,
      ])
    precondition(
      examples.discover(signedIn: true, author: "Other", showcases: false, interests: []).isEmpty)
    print("Passed profile field, audience, ranking and portfolio discovery checks.")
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
