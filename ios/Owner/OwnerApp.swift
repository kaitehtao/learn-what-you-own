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
  func leave() {
    interests.removeAll()
    logoutKey = UUID()
    api = API()
    user = ""
    expires = .distantFuture
  }
}

@main struct OwnerApp: App {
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
      .onChange(of: phase) { _, _ in if Date() >= session.expires { session.leave() } }
      .task(id: session.expires) {
        if session.active {
          try? await Task.sleep(for: .seconds(max(0, session.expires.timeIntervalSinceNow)))
          if !Task.isCancelled { session.leave() }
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
        Link("Account settings", destination: site.appending(path: "account"))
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
  @State private var issue = ""
  @State private var busy = false
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Brand()
          Text(
            "Use your LearnWhatYouOwn email and password. Your session stays in memory until it expires or you close the app."
          ).font(.subheadline)
        }
        Section {
          TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
          SecureField("Password", text: $password).textContentType(.password)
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
                session.user = name
                session.expires = Date().addingTimeInterval(Double(login.expires_in))
                session.api = client
                session.loginSheet = false
              } catch { issue = error.localizedDescription }
            }
          }.disabled(busy || email.clean.isEmpty || password.isEmpty)
        }
        Link("Create an account or reset password", destination: site.appending(path: "login"))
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
