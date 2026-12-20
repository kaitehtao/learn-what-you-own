import Security
import SwiftUI
import UserNotifications

enum Vault {
  private static func key(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.learnwhatyouown.iphone.session",
      kSecAttrAccount as String: account,
    ]
  }
  static func read(_ account: String = "refresh") throws -> String? {
    var query = key(account)
    query[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data,
      let token = String(data: data, encoding: .utf8)
    else { throw Problem("Unlock this iPhone to continue.") }
    return token
  }
  static func store(_ value: String, account: String = "refresh") throws {
    let key = key(account)
    let attrs = [
      kSecValueData as String: Data(value.utf8) as Any,
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly as Any,
    ]
    var status = SecItemUpdate(key as CFDictionary, attrs as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(key.merging(attrs) { _, new in new } as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw Problem("Unable to save this session to Keychain.") }
  }
  static func clear(_ account: String = "refresh") { SecItemDelete(key(account) as CFDictionary) }
}

final class PushDelegate: NSObject, UIApplicationDelegate {
  @MainActor static weak var receiver: PushClient?
  func application(
    _ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken data: Data
  ) {
    Self.receiver?.registered(data.map { String(format: "%02x", $0) }.joined())
  }
  func application(
    _ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    Self.receiver?.message = "Push registration failed. You can still check notifications here."
  }
}

@MainActor @Observable final class PushClient {
  var message = ""
  private var token: String?
  private var client: API?
  private var registration: Task<Void, Never>?
  private var stopped = false
  private let preference = "memberPushEnabled"
  func restore(api: API) {
    guard (try? Vault.read(preference)) == "yes" else { return }
    Task { try? await start(api: api) }
  }
  func start(api: API) async throws {
    stopped = false
    #if targetEnvironment(simulator)
      throw Problem("Push requires a signed TestFlight build on an iPhone.")
    #else
      struct Availability: Decodable { let enabled: Bool }
      let service: Availability = try await api.get("notifications/device")
      guard service.enabled else {
        throw Problem("Push delivery isn’t configured yet. In-app alerts are available.")
      }
      guard
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
      else { throw Problem("Allow notifications in iPhone Settings.") }
      guard !Task.isCancelled, !stopped else { return }
      client = api
      PushDelegate.receiver = self
      message = "Registering this iPhone…"
      UIApplication.shared.registerForRemoteNotifications()
    #endif
  }
  func registered(_ value: String) {
    guard let client else { return }
    token = value
    registration = Task {
      do {
        try await client.change("notifications/device", ["token": value])
        guard !stopped else { return }
        try Vault.store("yes", account: preference)
        message = "Push enabled on this iPhone."
      } catch { message = "Couldn’t enable push. Please retry." }
    }
  }
  func stop(api: API) {
    stopped = true
    Vault.clear(preference)
    PushDelegate.receiver = nil
    client = nil
    UIApplication.shared.unregisterForRemoteNotifications()
    UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    if let token {
      let pending = registration
      Task {
        await pending?.value
        try? await api.change("notifications/device", ["token": token], method: "DELETE")
      }
    }
    token = nil
    message = "Push disabled on this iPhone."
  }
}

struct AlertsView: View {
  @Environment(Session.self) var session
  var body: some View {
    List {
      #if MEMBER_PUSH
        Section {
          if !session.remembered {
            Text("Use Stay signed in when logging in to enable push on this device.").font(
              .footnote)
          }
          Submit("Enable push on this iPhone") { try await session.push.start(api: session.api) }
            .disabled(!session.remembered)
          Button("Disable push on this iPhone") { session.push.stop(api: session.api) }
          if !session.push.message.isEmpty { Text(session.push.message).font(.footnote) }
        } footer: {
          Text("Lock screen alerts show a generic notice. Open the app to read details.")
        }
      #endif
      Section("\(session.notifications.unread) unread") {
        if !session.syncIssue.isEmpty { Text(session.syncIssue) }
        if session.notifications.unread > 0 {
          Submit("Mark all as read") { try await mark(nil) }
        }
        if session.notifications.notifications.isEmpty { Text("No recent notifications.") }
        ForEach(session.notifications.notifications) { item in
          VStack(alignment: .leading, spacing: 6) {
            Text(item.title).font(.headline)
            Text(item.detail)
            Text(String(item.createdAt.prefix(10))).font(.caption).foregroundStyle(.secondary)
            if item.readAt == nil { Submit("Mark as read") { try await mark(item.id) } }
          }
        }
      }
    }.navigationTitle("Notifications").toolbar(.visible, for: .navigationBar).refreshable {
      await session.sync()
    }
  }
  func mark(_ id: Int?) async throws {
    try await session.api.change("notifications", ReadNotice(id: id), method: "PATCH")
    await session.sync()
  }
}
