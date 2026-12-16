import SwiftUI

struct ThesisEditor: View {
  @State var draft: ThesisDraft
  let changed: () -> Void
  @State private var sourceTitle = ""
  @State private var address = ""
  @State private var preview = false
  @State private var completed = false
  @Environment(Session.self) private var session
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Form {
      if completed {
        Section {
          Label(
            draft.submitForReview ? "Submitted for review" : "Private draft saved",
            systemImage: "checkmark.circle.fill")
          Text("Find this thesis under Community → Mine.")
          Button("Done") {
            changed()
            dismiss()
          }
        }
      } else if preview {
        Section("Preview · " + draft.visibility.capitalized) {
          Text(draft.title).font(.title2.bold())
          Text("@" + session.user + " · " + draft.tickers.joined(separator: " · "))
          Text(draft.body)
        }
        ThesisSections(
          bull: draft.bullCase, bear: draft.bearCase, risks: draft.risks, valuation: draft.valuation
        )
        Section("Evidence") {
          ForEach(draft.citations.indices, id: \.self) { SourceLine(citation: draft.citations[$0]) }
        }
        Section("Disclosures") {
          Text("Position: " + draft.positionDisclosure)
          Text("Conflicts: " + draft.conflictDisclosure)
        }
        Section {
          Button("Back to editing") { preview = false }
          Submit(draft.submitForReview ? "Submit to editors" : "Save private draft") {
            if let message = draft.problem { throw Problem(message) }
            try await session.api.change(
              "publications", draft, method: draft.id == nil ? "POST" : "PATCH")
            completed = true
          }
        } footer: {
          Text(
            draft.submitForReview
              ? "Reviewers receive this text and its sources. The selected audience can read it only after approval."
              : "This draft stays in your account. It won’t appear in the public feed.")
        }
      } else {
        Section("Your thesis") {
          TextField("Title", text: $draft.title)
          TextField("How does the business earn money?", text: $draft.body, axis: .vertical)
            .lineLimit(3...10)
        }
        Section("Test the idea") {
          TextField("Bull case · What could go right?", text: $draft.bullCase, axis: .vertical)
          TextField(
            "Bear case · What is the strongest objection?", text: $draft.bearCase, axis: .vertical)
          TextField(
            "Valuation · What does the price assume?", text: $draft.valuation, axis: .vertical)
          TextField("What result would change your mind?", text: $draft.risks, axis: .vertical)
        }
        Section {
          ForEach(draft.citations.indices, id: \.self) { index in
            SourceLine(citation: draft.citations[index])
          }.onDelete { draft.citations.remove(atOffsets: $0) }
          TextField("Source title", text: $sourceTitle)
          TextField("https://…", text: $address).keyboardType(.URL).textInputAutocapitalization(
            .never
          ).autocorrectionDisabled()
          Button("Add source") {
            draft.citations.append(
              Citation(title: sourceTitle.clean, url: address.clean, date: nil, excerpt: nil))
            sourceTitle = ""
            address = ""
          }.disabled(
            sourceTitle.clean.isEmpty || sourceTitle.count > 240 || address.clean.source == nil
              || address.count > 2000 || draft.citations.count >= 50)
        } header: {
          Text("Evidence · \(draft.citations.count) of 50")
        } footer: {
          Text(
            "Link each material claim to evidence. Use public links only. Swipe a source to remove it."
          )
        }
        Section("Disclosure & audience") {
          TextField(
            "Position in the company, or None", text: $draft.positionDisclosure, axis: .vertical)
          TextField(
            "Conflicts of interest, or None", text: $draft.conflictDisclosure, axis: .vertical)
          Picker("Audience", selection: $draft.visibility) {
            Text("Private draft").tag("private")
            Text("Followers after review").tag("followers")
            Text("Public after review").tag("public")
          }
        }
        Section {
          if let issue = draft.problem { Text(issue).font(.footnote).foregroundStyle(.secondary) }
          if !address.isEmpty || !sourceTitle.isEmpty {
            Text("Add or clear the unfinished source.")
          }
          Button("Preview thesis") { preview = true }.disabled(
            draft.problem != nil || !address.isEmpty || !sourceTitle.isEmpty)
        }
      }
    }.navigationTitle(draft.tickers.first ?? "Thesis").navigationBarTitleDisplayMode(.inline)
      .onDisappear { if completed { session.feedRevision += 1 } }
  }
}

struct ThesisSections: View {
  let bull, bear, risks, valuation: String?
  var body: some View {
    if let bull, !bull.isEmpty { Section("Bull case") { Text(bull) } }
    if let bear, !bear.isEmpty { Section("Bear case") { Text(bear) } }
    if let valuation, !valuation.isEmpty { Section("Valuation") { Text(valuation) } }
    if let risks, !risks.isEmpty { Section("Risks & disproof") { Text(risks) } }
  }
}

struct ResearchSections: View {
  let post: Post
  var body: some View {
    ThesisSections(
      bull: post.bullCase, bear: post.bearCase, risks: post.risks, valuation: post.valuation)
    if let catalysts = post.catalysts, !catalysts.isEmpty {
      Section("Catalysts") { Text(catalysts) }
    }
    if let citations = post.citations, !citations.isEmpty {
      Section("Evidence") {
        ForEach(citations.indices, id: \.self) { index in
          let source = citations[index]
          VStack(alignment: .leading, spacing: 6) {
            if source.link != nil {
              SourceLine(citation: source)
            } else {
              Text(source.title ?? "Source")
            }
            if let excerpt = source.excerpt, !excerpt.isEmpty { Text(excerpt).font(.footnote) }
          }
        }
      }
    }
  }
}

struct Discussion: View {
  let post: Post
  @Environment(Session.self) var session
  @State private var version = 0
  @State private var reply = ""
  @State private var reviewing = false
  var body: some View {
    Section("Discussion") {
      Remote(
        key: "\(post.id)-\(version)-\(session.user)",
        fetch: { () -> ThreadResponse in
          try await session.api.get("publications", ["id": String(post.id)])
        }
      ) { thread in
        if session.active {
          let saved = thread.publication.bookmarked == true
          Submit(saved ? "Remove bookmark" : "Bookmark research") {

            try await session.api.change(
              "publications", PublicationBookmark(publicationId: post.id, bookmarked: !saved))
            version += 1
          }
        }
        if thread.comments.isEmpty {
          Text("Which assumption would you test first?").foregroundStyle(.secondary)
        }
        ForEach(thread.comments) { comment in
          VStack(alignment: .leading, spacing: 8) {
            NavigationLink("@" + comment.author_username) {
              Profile(username: comment.author_username)
            }
            Text(comment.body).textSelection(.enabled)
            Text(String(comment.created_at.prefix(10))).font(.caption).foregroundStyle(.secondary)
          }
          if session.active && session.user != comment.author_username {
            NavigationLink("Report comment") { Report(kind: "comment", id: String(comment.id)) }
              .font(.caption)
          }
        }
        if session.active {
          if reviewing {
            Text(reply.clean)
            Text("This comment appears immediately to readers of this post under @\(session.user).")
              .font(.caption)
            Button("Edit comment") { reviewing = false }
            Submit("Post comment") {

              try await session.api.change(
                "publications", PublicationComment(publicationId: post.id, body: reply.clean))
              reply = ""
              reviewing = false
              version += 1
            }
          } else {
            TextField("Question an assumption or cite evidence", text: $reply, axis: .vertical)
              .lineLimit(2...8)
            Button("Preview comment") { reviewing = true }.disabled(
              reply.clean.isEmpty || reply.utf16.count > 3000)
          }
        } else {
          Button("Sign in to discuss") { session.loginSheet = true }
        }
      }
    }
  }
}
