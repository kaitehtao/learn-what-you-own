import SwiftUI

struct Community: View {
  @Environment(Session.self) var session
  @State private var name = ""
  @State private var feed = ""
  var body: some View {
    List {
      Section {
        TextField("Find a member by username", text: $name).textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        if name.handle.validHandle {
          NavigationLink("View @" + name.handle) { Profile(username: name.handle) }
        }
      }
      Section("Study together") {
        NavigationLink {
          StudyEntry(ticker: "AAPL")
        } label: {
          Label("Practice with Apple’s filings", systemImage: "graduationcap")
        }
        Text("Open any company and choose Study the business to build your own case.").font(
          .footnote
        ).foregroundStyle(.secondary)
      }
      Section("Contributors") {
        Remote(key: "people", fetch: { () -> People in try await API().get("contributors") }) {
          data in
          ForEach(data.contributors.prefix(10)) { person in
            NavigationLink {
              Profile(username: person.username)
            } label: {
              Label("@" + person.username, systemImage: "person.crop.circle.fill").font(.headline)
            }
          }
          if data.contributors.isEmpty { Text("No ranked contributors yet.") }
        }
      }
      Section("Research & showcases") {
        if session.active {
          Picker("Posts", selection: $feed) {
            Text("Everyone").tag("")
            Text("Following").tag("following")
            Text("Saved").tag("bookmarks")
            Text("Mine").tag("mine")
          }.pickerStyle(.segmented)
        }
        PostRows(filter: ["feed": feed])
      }
      Link("Community guidelines", destination: site.appending(path: "community-guidelines"))
    }.navigationTitle("Community").toolbar { AccountButton() }
  }
}
struct Profile: View {
  @Environment(Session.self) var session
  @State private var version = 0
  let username: String
  var body: some View {
    Remote(
      key: "\(version)-\(session.user)",
      fetch: { () -> Member in try await session.api.get("members/" + username) }
    ) { member in
      List {
        Section {
          Text(member.profile.displayName ?? username).font(.title2.bold())
          Text("\(member.followerCount) followers  ·  \(member.followingCount) following")
            .foregroundStyle(.secondary)
          if let bio = member.profile.bio, !bio.isEmpty { Text(bio) }
          if let style = member.profile.investmentStyle, !style.isEmpty { Text(style).italic() }
          if session.active && !member.isOwnProfile {
            Submit(member.isFollowing ? "Unfollow" : "Follow") {
              struct Follow: Encodable {
                let username: String
                let follow: Bool
              }
              try await session.api.change(
                "follows", Follow(username: username, follow: !member.isFollowing))
              version += 1
            }
            NavigationLink("Private message") { Compose(to: username) }
            Safety(username: username)
          } else if !session.active {
            Button("Sign in to follow or message") { session.loginSheet = true }
          }
        }
        Section("Research & showcases") { PostRows(filter: ["author": username]) }
      }
    }.navigationTitle("@" + username).navigationBarTitleDisplayMode(.inline)
  }
}
struct Safety: View {
  let username: String
  var messageID: Int?
  @Environment(Session.self) var session
  @State private var feedback = ""
  @State private var confirm = false
  var body: some View {
    Button("Block @" + username, role: .destructive) { confirm = true }
      .confirmationDialog("Block this member?", isPresented: $confirm) {
        Button("Block member", role: .destructive) {
          Task {
            do {
              try await session.api.change("safety", ["action": "block", "username": username])
              feedback = "Member blocked."
            } catch { feedback = error.localizedDescription }
          }
        }
      }
    NavigationLink("Report for review") {
      Report(
        kind: messageID == nil ? "member" : "message", id: messageID.map(String.init) ?? username)
    }
    if !feedback.isEmpty { Text(feedback) }
  }
}
struct Report: View {
  let kind, id: String
  @State private var reason = "spam"
  @State private var details = ""
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Picker("Reason", selection: $reason) {
        ForEach(
          ["spam", "harassment", "privacy", "misinformation", "copyright", "conflict", "other"],
          id: \.self
        ) { Text($0.capitalized).tag($0) }
      }
      TextField("Details", text: $details, axis: .vertical)
      Submit("Send to moderators") {
        try await session.api.change(
          "safety",
          [
            "action": "report", "entityType": kind, "entityId": id, "reasonCode": reason,
            "details": details,
          ])
        dismiss()
      }
    }.navigationTitle("Report")
  }
}
struct PostRows: View {
  let filter: [String: String]
  @Environment(Session.self) var session
  @State private var version = 0
  var body: some View {
    Remote(
      key: "\(filter)-\(version)-\(session.feedRevision)-\(session.user)",
      fetch: { () -> Feed in try await session.api.get("publications", filter) }
    ) { data in
      let posts = data.publications.filter { filter["feed"] == "mine" || $0.published }
      if posts.isEmpty {
        Text(
          "No research here yet. Start with a company’s filings and write a thesis, or follow a contributor."
        ).foregroundStyle(
          .secondary)
      }
      ForEach(posts) { post in
        NavigationLink {
          PostView(post: post) { version += 1 }
        } label: {
          VStack(alignment: .leading, spacing: 6) {
            Text(post.title).font(.headline)
            Text("@" + post.authorUsername + " · " + post.visibility.capitalized).font(.caption)
            if !post.tickers.isEmpty {
              Text(post.tickers.joined(separator: "   ")).foregroundStyle(Color.ocean).font(
                .subheadline.bold())
            }
            if post.status != "published" {
              Text(post.status.capitalized + " · " + post.editorialStatus).font(.caption)
            }
          }
        }
      }
    }
  }
}
struct PostView: View {
  let post: Post
  let changed: () -> Void
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  @State private var confirm = false
  var body: some View {
    List {
      Text(post.title).font(.title.bold())
      NavigationLink("@" + post.authorUsername) { Profile(username: post.authorUsername) }
      ForEach(post.tickers, id: \.self) { ticker in
        NavigationLink(ticker) { Dossier(ticker: ticker) }
      }
      if let summary = post.summary, !summary.isEmpty { Text(summary).font(.headline) }
      Text(post.body ?? "")
      ResearchSections(post: post)
      if session.active && session.user == post.authorUsername && post.editable {
        NavigationLink("Continue private draft") {
          ThesisEditor(draft: ThesisDraft(post: post), changed: changed)
        }
      }
      Section("Disclosures") {
        Text(post.positionDisclosure ?? "")
        Text(post.conflictDisclosure ?? "")
      }
      if post.published { Discussion(post: post) }
      Link(
        "Read full research on the website",
        destination: site.appending(path: "research/community").appending(queryItems: [
          URLQueryItem(name: "id", value: String(post.id))
        ]))
      if session.user == post.authorUsername && post.status != "withdrawn" {
        Toggle("I want to withdraw this post", isOn: $confirm)
        if confirm {
          Submit("Withdraw post") {
            try await session.api.change(
              "publications", ["id": String(post.id), "action": "withdraw"], method: "PATCH")
            changed()
            dismiss()
          }
        }
      } else if session.active {
        NavigationLink("Report post") { Report(kind: "publication", id: String(post.id)) }
      }
    }.navigationTitle("Member research").navigationBarTitleDisplayMode(.inline)
  }
}

struct Letters: View {
  @State private var folder = "inbox"
  @State private var version = 0
  @Environment(Session.self) var session
  var body: some View {
    VStack {
      Picker("Folder", selection: $folder) {
        Text("Inbox").tag("inbox")
        Text("Sent").tag("sent")
      }.pickerStyle(.segmented).padding(.horizontal)
      Remote(
        key: folder + String(version),
        fetch: { () -> Mailbox in try await session.api.get("messages", ["folder": folder]) }
      ) { box in
        List {
          if box.messages.isEmpty {
            ContentUnavailableView("No messages", systemImage: "envelope.open")
          }
          ForEach(box.messages) { message in
            NavigationLink {
              Letter(message: message) { version += 1 }
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                HStack {
                  if message.direction == "received" && message.readAt == nil {
                    Circle().fill(.blue).frame(width: 8, height: 8)
                  }
                  Text("@" + message.peer).font(.headline)
                  Spacer()
                  Text(String(message.createdAt.prefix(10))).font(.caption).foregroundStyle(
                    .secondary)
                }
                Text(message.subject).font(.subheadline.bold())
                Text(message.body).lineLimit(2).foregroundStyle(.secondary)
              }.padding(.vertical, 6)
            }
          }
        }
      }
    }.background(Color(uiColor: .systemGroupedBackground)).navigationTitle("Messages")
      .toolbar {
        AccountButton()
        NavigationLink {
          Compose(to: "") {
            folder = "sent"
            version += 1
          }
        } label: {
          Label("Compose", systemImage: "square.and.pencil")
        }
      }
  }
}
struct Letter: View {
  let message: Message
  let changed: () -> Void
  @Environment(Session.self) var session
  @State private var marked = false
  var body: some View {
    List {
      NavigationLink("@" + message.peer) { Profile(username: message.peer) }
      Section(message.visibility.capitalized + " · " + message.createdAt.prefix(10)) {
        Text(message.subject).font(.title2.bold())
        Text(message.body).textSelection(.enabled)
        NavigationLink("Reply privately") {
          Compose(to: message.peer, subject: String(("Re: " + message.subject).prefix(120)))
        }
        if message.direction == "received" && message.readAt == nil && !marked {
          Submit("Mark as read") {
            try await session.api.change("messages", ["id": message.id], method: "PATCH")
            marked = true
          }
        }
      }
      if message.direction == "received" {
        Section("Safety") { Safety(username: message.peer, messageID: message.id) }
      }
    }.onDisappear { if marked { changed() } }
  }
}
struct Compose: View {
  @State var to: String
  @State var subject = ""
  @State private var text = ""
  var sent: () -> Void = {}
  @Environment(Session.self) private var session
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    Form {
      Section("Private message") {
        TextField("Recipient username", text: $to).textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        TextField("Subject", text: $subject)
        TextField("Write a message", text: $text, axis: .vertical).lineLimit(5...15)
      }
      Text("\(text.count) / 5,000 characters").font(.caption)
      Submit("Send privately") {
        try await session.api.change(
          "messages",
          [
            "recipientUsername": to.handle, "subject": subject.clean, "body": text.clean,
            "visibility": "private",
          ])
        sent()
        dismiss()
      }.disabled(
        !to.handle.validHandle || !(1...120).contains(subject.clean.count)
          || !(1...5000).contains(text.clean.count))
    }.navigationTitle("Compose")
  }
}
