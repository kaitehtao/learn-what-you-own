import SwiftUI

struct Profile: View {
  @Environment(Session.self) var session
  @State private var version = 0
  @State private var snapshots = false
  let username: String

  var body: some View {
    Remote(
      key: "\(username)-\(version)-\(session.user)",
      fetch: { () -> Member in
        let result: Member = try await session.api.get("members/" + username)
        guard result.profile.username.lowercased() == username.lowercased() else {
          throw Problem("Member unavailable.")
        }
        return result
      }
    ) { member in
      let profile = member.profile
      let activity = member.researchActivity
      List {
        Section {
          VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
              Text(String(profile.username.prefix(1)).uppercased()).font(.title.bold())
                .frame(width: 52, height: 52).background(.white.opacity(0.16), in: Circle())
              VStack(alignment: .leading) {
                let display = profile.displayName?.clean ?? ""
                Text(display.isEmpty ? profile.username : display).font(.title2.bold())
                Text("@" + profile.username).foregroundStyle(.mint)
              }
            }
            if let bio = profile.bio, !bio.isEmpty { Text(bio).font(.subheadline) }
            if let credential = profile.credential, !credential.isEmpty {
              Label(credential, systemImage: "checkmark.seal.fill").font(.footnote.bold())
            }
          }.foregroundStyle(.white).padding(.vertical, 8).listRowBackground(
            Rectangle().fill(Color.navy.gradient))
          network("Followers", member.followers, member.followerCount)
          network("Following", member.following, member.followingCount)
          if session.active && member.isOwnProfile && profile.username == session.user {
            NavigationLink("Edit public profile") {
              Remote(
                key: session.user, fetch: { () -> Account in try await session.api.get("account") }
              ) { account in
                ProfileEditor(edit: PublicEdit(account.profile)) { version += 1 }
              }.navigationTitle("Edit profile")
            }
          } else if !session.active {
            Button("Sign in to follow or message") { session.loginSheet = true }
          } else if !member.isOwnProfile {
            Submit(member.isFollowing ? "Unfollow" : "Follow") {
              struct Follow: Encodable {
                let username: String
                let follow: Bool
              }
              try await session.api.change(
                "follows", Follow(username: profile.username, follow: !member.isFollowing))
              session.feedRevision += 1
              version += 1
            }
            NavigationLink("Private message") { Compose(to: profile.username) }
          }
        }
        Section("Research record") {
          LabeledContent(
            "Approved contributions", value: count(activity.approvedContributions, 250))
          LabeledContent("Companies covered", value: String(activity.companiesCovered))
          if !activity.expertise.isEmpty {
            Text(activity.expertise.joined(separator: " · ")).font(.subheadline)
          }
          if !member.corrections.isEmpty {
            NavigationLink("Published corrections (\(count(activity.publishedCorrections,25)))") {
              List(member.corrections) { correction in
                VStack(alignment: .leading, spacing: 8) {
                  Text(String(correction.createdAt.prefix(10))).font(.caption).foregroundStyle(
                    .secondary)
                  Text(correction.summary)
                  if let url = correction.sourceUrl?.source {
                    Link("Read source", destination: url)
                  }
                }
              }.navigationTitle("Corrections")
            }
          }
          if activity.approvedContributions >= 250 {
            Text("Coverage reflects the latest 250 approved contributions.").font(.footnote)
          }
        }
        if profile.investmentStyle?.isEmpty == false || profile.timeHorizon?.isEmpty == false
          || !profile.expertiseAreas.isEmpty || profile.linkedinUrl?.source != nil
          || profile.websiteUrl?.source != nil
        {
          Section("Investment approach") {
            if let style = profile.investmentStyle, !style.isEmpty { Text(style) }
            if let horizon = profile.timeHorizon, !horizon.isEmpty {
              LabeledContent("Time horizon", value: horizon)
            }
            if !profile.expertiseAreas.isEmpty {
              LabeledContent("Interests", value: profile.expertiseAreas.joined(separator: ", "))
            }
            if let url = profile.linkedinUrl?.source { Link("LinkedIn", destination: url) }
            if let url = profile.websiteUrl?.source { Link("Website", destination: url) }
          }
        }
        Section("Posts") {
          Picker("Show", selection: $snapshots) {
            Text("All posts").tag(false)
            Text("Showcases").tag(true)
          }.pickerStyle(.segmented)
          PostRows(filter: ["author": profile.username], showcases: snapshots)
        }
        if session.active && !member.isOwnProfile { Section { Safety(username: profile.username) } }
      }
    }.navigationTitle("Investor profile").navigationBarTitleDisplayMode(.inline)
  }

  private func count(_ value: Int, _ cap: Int) -> String {
    String(value) + (value >= cap ? "+" : "")
  }

  private func network(_ title: String, _ people: [Member.Person], _ total: Int) -> some View {
    NavigationLink {
      List {
        if total >= 100 { Text("Showing up to 100 recent connections.").font(.footnote) }
        ForEach(people.indices, id: \.self) { index in
          if let handle = people[index].username, handle.validHandle {
            NavigationLink {
              Profile(username: handle)
            } label: {
              VStack(alignment: .leading) {
                if let name = people[index].display_name, !name.isEmpty {
                  Text(name).font(.headline)
                }
                Text("@" + handle)
              }
            }
          }
        }
      }.navigationTitle(title)
    } label: {
      LabeledContent(title, value: count(total, 100))
    }.disabled(people.isEmpty)
  }
}

private struct ProfileEditor: View {
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  @State var edit: PublicEdit
  let changed: () -> Void
  var body: some View {
    Form {
      Section("Public identity") {
        TextField("Display name", text: $edit.displayName)
        TextField("Biography", text: $edit.bio, axis: .vertical).lineLimit(2...6)
      }
      Section("Investment approach") {
        TextField("How do you evaluate a business?", text: $edit.investmentStyle, axis: .vertical)
        TextField("Time horizon", text: $edit.timeHorizon)
        TextField("Interests, separated by commas", text: $edit.expertiseAreas, axis: .vertical)
      }
      Section("Public preview") {
        Text(edit.displayName.clean.isEmpty ? edit.username : edit.displayName.clean).font(
          .headline)
        Text("@" + edit.username).foregroundStyle(.secondary)
        if !edit.bio.clean.isEmpty { Text(edit.bio.clean) }
        if !edit.investmentStyle.clean.isEmpty { Text(edit.investmentStyle.clean) }
        if !edit.timeHorizon.clean.isEmpty {
          LabeledContent("Time horizon", value: edit.timeHorizon.clean)
        }
        if !edit.expertiseAreas.clean.isEmpty { Text(edit.expertiseAreas.clean) }
      }
      Section {
        Text(
          "These details will be visible to everyone on the website and in the app. Leave out private information."
        ).font(.footnote)
        if let problem = edit.problem { Text(problem).foregroundStyle(.red) }
        Submit("Save public profile") {
          guard edit.username == session.user, session.active, edit.problem == nil else {
            throw Problem("Check your account and profile details.")
          }
          try await session.api.change("account", edit, method: "PATCH")
          dismiss()
          changed()
        }.disabled(edit.problem != nil || edit.username != session.user)
      }
    }.scrollDismissesKeyboard(.interactively)
  }
}
