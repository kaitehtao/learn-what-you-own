import SwiftUI

@MainActor @Observable final class Session {
  var api = API()
  var user = ""
  var logoutKey = UUID()
  var interests = Set<String>()
  var feedRevision = 0
  var loginSheet = false
  var active: Bool { api.token != nil }
  var expires = Date.distantFuture
  var restoring = true
  var syncIssue = ""
  var refreshing = false
  var notifications = Alerts(notifications: [], unread: 0)
  var synced = Set<String>()
  var topics: Set<String> { active ? synced : interests }
  var push = PushClient()
  var remembered = false
  var syncGeneration = UUID()
  func accept(_ login: API.Login, name: String) {
    let wasActive = active
    user = name
    expires = Date().addingTimeInterval(Double(login.expires_in))
    api = API(login.access_token)
    if remembered && !wasActive { push.restore(api: api) }
    syncIssue = ""
  }
  func resume() async {
    guard !refreshing else { return }
    refreshing = true
    defer {
      refreshing = false
      restoring = false
    }
    let key = logoutKey
    do {
      guard let saved = try Vault.read() else {
        if Date() >= expires { leave() }
        return
      }
      let login = try await API.refresh(saved)
      guard key == logoutKey else { return }
      try Vault.store(login.refresh_token)
      let account: Account = try await API(login.access_token).get("account")
      guard key == logoutKey else { return }
      guard let name = account.profile.username, name.validHandle else {
        throw SessionError.invalid
      }
      remembered = true
      accept(login, name: name)
    } catch {
      guard key == logoutKey else { return }
      if error is SessionError {
        leave()
        syncIssue = "Session ended. Sign in again."
      } else {
        if Date() >= expires { leave(forget: false) }
        syncIssue = "Couldn’t restore your session. Check your connection and retry."
      }
    }
  }
  func sync() async {
    guard active else { return }
    let key = logoutKey
    let generation = UUID()
    syncGeneration = generation
    do {
      async let alerts: Alerts = api.get("notifications")
      async let watch: ResearchHome.Watchlist = api.get("watchlist", ["compact": "1"])
      let (inbox, list) = try await (alerts, watch)
      guard key == logoutKey, generation == syncGeneration else { return }
      notifications = inbox
      synced = Set(list.items.map(\.ticker))
      syncIssue = ""
    } catch {
      if !Task.isCancelled && key == logoutKey && generation == syncGeneration {
        syncIssue = "Couldn’t sync watchlist and alerts."
      }
    }
  }
  func leave(forget: Bool = true) {
    if forget { Vault.clear() }
    if forget { push.stop(api: api) }
    remembered = false
    push = PushClient()
    notifications = Alerts(notifications: [], unread: 0)
    synced.removeAll()
    syncIssue = ""
    interests.removeAll()
    logoutKey = UUID()
    api = API()
    user = ""
    expires = .distantFuture
  }
}

@main struct OwnerApp: App {
  @UIApplicationDelegateAdaptor(PushDelegate.self) private var delegate
  @State private var session = Session()
  @State private var tab = 0
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      TabView(selection: $tab) {
        NavigationStack { ResearchHome() }.tabItem {
          Label("Research", systemImage: "magnifyingglass")
        }.tag(0)
        NavigationStack { Community() }.tabItem { Label("Community", systemImage: "person.2") }.tag(
          1)
        NavigationStack {
          if session.active {
            Letters()
          } else {
            Gate(
              title: "Messages", icon: "envelope",
              detail: "Ask a researcher a question or continue a private conversation.")
          }
        }.tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right") }.tag(2)
        NavigationStack {
          if session.active {
            Holdings()
          } else {
            Gate(
              title: "Portfolio", icon: "chart.pie",
              detail: "Track your holdings privately and choose which companies to showcase.")
          }
        }.tabItem { Label("Portfolio", systemImage: "chart.pie") }.tag(3)
      }
      .id(session.logoutKey)
      .sheet(isPresented: $session.loginSheet) { LoginView() }
      .environment(session)
      .tint(.ocean)
      .overlay {
        if phase != .active { Color(uiColor: .systemBackground).ignoresSafeArea().overlay(Brand()) }
      }
      .overlay {
        if session.restoring {
          Color(uiColor: .systemBackground).ignoresSafeArea().overlay(Brand())
        }
      }
      .task { await session.resume() }
      .task(id: "\(session.expires.timeIntervalSince1970)-\(phase == .active)") {
        guard phase == .active, session.active else { return }
        if Date() >= session.expires {
          await session.resume()
          return
        }
        await session.sync()
        while !Task.isCancelled && session.active {
          let seconds = session.expires.timeIntervalSinceNow
          if seconds <= 0 || (seconds <= 60 && session.remembered) {
            await session.resume()
            if Task.isCancelled || !session.active { return }
          }
          do {
            try await Task.sleep(
              for: .seconds(max(1, min(60, session.expires.timeIntervalSinceNow))))
          } catch { return }
          if session.expires.timeIntervalSinceNow > 60 { await session.sync() }
        }
      }
    }
  }
}

extension Color {
  static let ocean = Color(
    uiColor: UIColor {
      $0.userInterfaceStyle == .dark
        ? .systemTeal : UIColor(red: 0.02, green: 0.32, blue: 0.67, alpha: 1)
    })
  static let navy = Color(red: 0.035, green: 0.105, blue: 0.20)
}
struct Brand: View {
  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: "square.grid.2x2.fill").foregroundStyle(.blue)
      Text("LearnWhatYouOwn").font(.headline.bold())
    }
  }
}
struct AccountButton: View {
  @Environment(Session.self) var session
  var body: some View {
    if session.active {
      Menu {
        Text("@" + session.user)
        NavigationLink("Notifications (\(session.notifications.unread))") { AlertsView() }
        Link("Account settings", destination: site.appending(path: "account"))
        NavigationLink("Delete account") { AccountDeletion() }
        Link("Support", destination: site.appending(path: "feedback"))
        Link("Terms", destination: site.appending(path: "terms"))
        Link("Privacy policy", destination: site.appending(path: "privacy"))
        Button("Sign out", role: .destructive) { session.leave() }
      } label: {
        Label("Account", systemImage: "person.crop.circle.fill")
      }
    } else {
      Button("Sign in") { session.loginSheet = true }
    }
  }
}
struct Gate: View {
  @Environment(Session.self) var session
  let title, icon, detail: String
  var body: some View {
    ContentUnavailableView {
      Label(title, systemImage: icon)
    } description: {
      Text(detail)
    } actions: {
      Button("Sign in to continue") { session.loginSheet = true }.buttonStyle(.borderedProminent)
    }.navigationTitle(title)
  }
}
struct LoginView: View {
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  @State private var email = ""
  @State private var password = ""
  @State private var remember = false
  @State private var issue = ""
  @State private var busy = false
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Brand()
          Text(
            "Use your LearnWhatYouOwn email and password. Choose whether to keep this iPhone signed in using Keychain."
          ).font(.subheadline)
        }
        Section {
          TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
          SecureField("Password", text: $password).textContentType(.password)
          Toggle("Stay signed in on this iPhone", isOn: $remember)
          if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
          Button(busy ? "Signing in…" : "Sign in") {
            busy = true
            Task {
              defer {
                busy = false
                password = ""
              }
              do {
                let login = try await API.login(email: email, password: password)
                let client = API(login.access_token)
                let account: Account = try await client.get("account")
                guard let name = account.profile.username, name.validHandle else {
                  throw Problem("Finish setting up your username on the website.")
                }
                if remember { try Vault.store(login.refresh_token) } else { Vault.clear() }
                session.push.stop(api: session.api)
                session.push = PushClient()
                session.remembered = remember
                session.accept(login, name: name)
                session.loginSheet = false
              } catch { issue = error.localizedDescription }
            }
          }.disabled(busy || email.clean.isEmpty || password.isEmpty)
        }
        Link("Create an account or reset password", destination: site.appending(path: "login"))
        Link("Support", destination: site.appending(path: "feedback"))
        Link("Terms", destination: site.appending(path: "terms"))
        Link("Privacy policy", destination: site.appending(path: "privacy"))
      }.navigationTitle("Member access")
        .interactiveDismissDisabled(busy)
        .toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
    }
  }
}

struct Remote<Value, Content: View>: View {
  var key: String
  let fetch: () async throws -> Value
  @ViewBuilder var content: (Value) -> Content
  var body: some View {
    RemoteContent(fetch: fetch, content: content).id(key)
  }
}

private struct RemoteContent<Value, Content: View>: View {
  let fetch: () async throws -> Value
  let content: (Value) -> Content
  @State private var value: Value?
  @State private var issue: String?
  @State private var generation = UUID()
  func load() async {
    let id = UUID()
    generation = id
    issue = nil
    do {
      let result = try await fetch()
      if !Task.isCancelled && id == generation { value = result }
    } catch {
      if !Task.isCancelled && id == generation { issue = error.localizedDescription }
    }
  }
  var body: some View {
    Group {
      if let issue {
        ContentUnavailableView {
          Label("Couldn’t load", systemImage: "wifi.exclamationmark")
        } description: {
          Text(issue)
        } actions: {
          Button("Try again") { Task { await load() } }
        }
      } else if let value {
        content(value)
      } else {
        // A Group in a List forwards tasks to every row. Only load from the placeholder.
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
          .task { await load() }
      }
    }.refreshable { await load() }
  }
}

struct Submit: View {
  let title: String
  let action: () async throws -> Void
  @State private var busy = false
  @State private var issue = ""
  init(_ title: String, action: @escaping () async throws -> Void) {
    self.title = title
    self.action = action
  }
  var body: some View {
    Button(busy ? "Working…" : title) {
      busy = true
      Task {
        defer { busy = false }
        do { try await action() } catch { issue = error.localizedDescription }
      }
    }.disabled(busy).alert(
      "Couldn’t complete request",
      isPresented: Binding(get: { !issue.isEmpty }, set: { _ in issue = "" })
    ) {
      Button("OK") {}
    } message: {
      Text(issue)
    }
  }
}

private struct AccountDeletion: View {
  @Environment(Session.self) var session
  @State private var confirmation = ""
  @State private var revision = UUID()
  private let path = "account/deletion-request"

  var body: some View {
    let phrase = "REQUEST DELETE @" + session.user
    Remote(
      key: session.user + revision.uuidString,
      fetch: { () -> DeletionStatus in
        try await session.api.get(path)
      }
    ) { state in
      Form {
        if state.pending {
          Section("Deletion requested") {
            Text("Your request is awaiting review. You can cancel it while it is pending.")
            Submit("Cancel deletion request") {
              try await session.api.change(path, [String: String](), method: "DELETE")
              revision = UUID()
            }
          }
        } else {
          Section("Delete @" + session.user) {
            Text(
              "This requests permanent deletion of your account and associated data across the app and website. An administrator reviews the request before deletion. Once deleted, your account cannot be restored."
            )
            Text("To confirm, type the following exactly.")
            Text(phrase).font(.body.monospaced()).textSelection(.enabled)
            TextField("Confirmation", text: $confirmation)
              .textInputAutocapitalization(.never).autocorrectionDisabled()
            Submit("Request account deletion") {
              try await session.api.change(path, ["confirmation": phrase])
              confirmation = ""
              revision = UUID()
            }.disabled(confirmation != phrase).tint(.red)
          }
        }
        Link("Privacy policy", destination: site.appending(path: "privacy"))
      }
    }.navigationTitle("Delete account").toolbar(.visible, for: .navigationBar)
  }
}
