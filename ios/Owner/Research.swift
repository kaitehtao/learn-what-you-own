import SwiftUI

struct ResearchHome: View {
  @FocusState private var searching: Bool
  @State private var query = ""
  @State private var market = "listed"
  @State private var page = 1
  @State private var watchRevision = 0
  @Environment(Session.self) var session
  struct Watchlist: Decodable {
    struct Item: Decodable { let ticker: String }
    let items: [Item]
  }
  var body: some View {
    VStack(spacing: 10) {
      HStack {
        Brand()
        Spacer()
        AccountButton().buttonStyle(.bordered)
      }.padding(.horizontal)
      if !session.syncIssue.isEmpty {
        Button(session.syncIssue + " Retry") {
          Task { if session.active { await session.sync() } else { await session.resume() } }
        }.font(.footnote).disabled(session.refreshing)
      }
      HStack {
        Image(systemName: "magnifyingglass")
        TextField("Search by ticker or company", text: $query).autocorrectionDisabled().submitLabel(
          .search
        ).focused($searching).onSubmit { searching = false }
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.accessibilityLabel("Clear")
        }
        if searching {
          Button("Done") { searching = false }.accessibilityIdentifier("dismissSearch")
        }
      }.padding(13).background(
        Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15)
      ).padding(.horizontal)
      Picker("Browse", selection: $market) {
        Text("Listed").tag("listed")
        Text("OTC").tag("otc")
        Text("Watchlist").tag("saved")
      }.pickerStyle(.segmented).padding(.horizontal)
      if market == "saved" {
        if session.active {
          Remote(
            key: "saved-\(watchRevision)",
            fetch: { () -> Watchlist in try await session.api.get("watchlist") }
          ) { watch in
            List {
              if watch.items.isEmpty {
                Text("Save a company from its research page to see it here.")
              }
              ForEach(
                watch.items.filter {
                  query.clean.isEmpty || $0.ticker.localizedCaseInsensitiveContains(query.clean)
                }, id: \.ticker
              ) { item in
                NavigationLink(item.ticker) { Dossier(ticker: item.ticker) }
              }
            }
          }
        } else {
          Gate(
            title: "Watchlist", icon: "bookmark",
            detail: "Save companies to your account across devices.")
        }
      } else {
        Remote(
          key: "\(market)-\(query)-\(page)",
          fetch: { () -> Universe in
            if !query.isEmpty { try await Task.sleep(for: .milliseconds(320)) }
            return try await API().get(
              "universe",
              [
                "q": query.clean, "market": market, "sort": "market_cap", "direction": "desc",
                "page": "\(page)", "pageSize": "25",
              ])
          }
        ) { directory in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
              if query.isEmpty && page == 1 && market == "listed" {
                NavigationLink {
                  Dossier(ticker: "AAPL", name: "Apple")
                } label: {
                  Spotlight()
                }.buttonStyle(.plain).accessibilityIdentifier("spotlight")
                NavigationLink {
                  StudyEntry(ticker: "AAPL")
                } label: {
                  HStack {
                    Label("Start the four-part Apple study", systemImage: "graduationcap.fill")
                    Spacer()
                    Image(systemName: "arrow.right")
                  }.font(.subheadline.bold()).padding(14)
                    .background(Color.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
                }.accessibilityIdentifier("startStudy")
              }
              HStack {
                Text(query.isEmpty ? "Browse companies" : "Search results").font(.title3.bold())
                Spacer()
                Text(directory.total, format: .number).font(.subheadline.monospacedDigit())
                  .foregroundStyle(.secondary)
              }
              if directory.companies.isEmpty { ContentUnavailableView.search(text: query) }
              ForEach(directory.companies) { stock in
                NavigationLink {
                  Dossier(ticker: stock.ticker, name: stock.name)
                } label: {
                  HStack(spacing: 13) {
                    Text(stock.ticker).font(.system(.subheadline, design: .rounded, weight: .bold))
                      .minimumScaleFactor(0.55).lineLimit(1).frame(width: 63, height: 46)
                      .foregroundStyle(Color.ocean).background(
                        Color.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                      Text(stock.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                      Text(
                        [stock.exchange, stock.sector].compactMap { $0 }.joined(separator: " · ")
                      ).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(
                      .tertiary)
                  }.padding(12).background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
              }
              HStack {
                if page > 1 { Button("Previous") { page -= 1 } }
                Spacer()
                if page * 25 < directory.total { Button("Next 25") { page += 1 } }
              }.padding(.bottom, 24)
            }.padding(.horizontal).padding(.top, 5)
          }.id(page)
        }
      }
    }.background(Color(uiColor: .systemGroupedBackground))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar(.hidden, for: .navigationBar)
      .onAppear { if market == "saved" { watchRevision += 1 } }
      .onChange(of: query) { page = 1 }.onChange(of: market) {
        page = 1
        query = ""
      }
  }
}
struct Spotlight: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("RESEARCH SPOTLIGHT").font(.caption2.bold()).tracking(1.6).foregroundStyle(.cyan)
        Spacer()
        Image(systemName: "arrow.up.right.circle.fill").font(.title2)
      }
      Text("What drives Apple’s\nbusiness?").font(
        .system(.title, design: .serif, weight: .semibold))
      Text("AAPL    /    Thesis, risks & filings").font(.subheadline.weight(.medium))
        .foregroundStyle(.white.opacity(0.84))
    }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
      .background(alignment: .trailing) {
        ZStack {
          ForEach(0..<7) { n in
            Circle().stroke(.cyan.opacity(0.18), lineWidth: 1.5).frame(width: CGFloat(65 + n * 29))
          }
        }.offset(x: 83, y: 39)
      }.foregroundStyle(.white)
      .background(
        LinearGradient(
          colors: [.navy, Color(red: 0.03, green: 0.25, blue: 0.46)], startPoint: .leading,
          endPoint: .trailing)
      )
      .clipShape(RoundedRectangle(cornerRadius: 23))
  }
}

struct Dossier: View {
  let ticker: String
  var name: String = ""
  @State private var section = "Thesis"
  @State private var notice = ""
  @Environment(Session.self) var session
  var body: some View {
    Remote(
      key: ticker, fetch: { () -> Research in try await API().get("research", ["ticker": ticker]) }
    ) { data in
      List {
        Section {
          if !name.isEmpty { Text(name).font(.headline) }
          Label("\(data.sourceCount) research sources", systemImage: "doc.text.magnifyingglass")
            .foregroundStyle(.secondary)
          Link("Full company dossier", destination: companyURL(ticker))
          NavigationLink {
            Study(ticker: ticker, research: data)
          } label: {
            Label("Study the business", systemImage: "graduationcap.fill")
              .font(.headline).foregroundStyle(Color.ocean)
          }.accessibilityIdentifier("study")
          if session.active {
            let saved = session.synced.contains(ticker)
            Submit(saved ? "Remove from watchlist & For you" : "Save to watchlist & For you") {
              try await session.api.change(
                "watchlist", ["ticker": ticker], method: saved ? "DELETE" : "POST")
              await session.sync()
            }
          } else {
            let selected = session.interests.contains(ticker)
            Button {
              if selected {
                session.interests.remove(ticker)
              } else {
                session.interests.insert(ticker)
              }
            } label: {
              Label(
                selected ? "Remove from For you" : "Prioritize in For you",
                systemImage: selected ? "star.fill" : "star")
            }.accessibilityIdentifier("interest")
          }
          if session.active {
            NavigationLink("Add to portfolio") { AddPosition(symbol: ticker) {} }
          }
          if !notice.isEmpty { Text(notice).font(.footnote) }
        }
        Picker("Research", selection: $section) {
          ForEach(["Thesis", "Filings", "Community"], id: \.self) { Text($0) }
        }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        if section == "Thesis" {
          if data.claims.isEmpty {
            Text("No published analysis yet. Check the full dossier for updates.")
          }
          let order = [
            "owner_summary", "business_model", "revenue_model", "bull_case", "bear_case",
            "opportunity", "thesis_breaker",
          ]
          ForEach(
            data.claims.sorted {
              (order.firstIndex(of: $0.section) ?? 99) < (order.firstIndex(of: $1.section) ?? 99)
            }
          ) { item in
            VStack(alignment: .leading, spacing: 10) {
              Text(item.section.replacingOccurrences(of: "_", with: " ").capitalized).font(
                .title3.bold())
              Text(
                item.claimType.replacingOccurrences(of: "_", with: " ").capitalized + " · "
                  + (item.evidenceDate ?? "")
              ).font(.caption).foregroundStyle(.secondary)
              Text(item.claim).lineSpacing(4).textSelection(.enabled)
              if let url = item.sourceUrl?.source {
                Link(item.sourceTitle ?? "Evidence", destination: url).font(.footnote.bold())
              }
            }.padding(.vertical, 8)
          }
        } else if section == "Filings" {
          if data.facts.isEmpty { Text("No filing figures available.") }
          ForEach(data.facts) { fact in
            VStack(alignment: .leading, spacing: 5) {
              Text(fact.label).font(.headline)
              Text(
                fact.value.formatted(.number.precision(.fractionLength(0...4))) + " " + fact.unit
              ).monospacedDigit()
              Text("Period ended " + fact.periodEnd).font(.caption).foregroundStyle(.secondary)
              if let url = fact.sourceUrl?.source {
                Link("SEC · " + fact.form, destination: url).font(.footnote.bold())
              }
            }
          }
        } else {
          Section("Start a discussion") {
            NavigationLink("Build a sourced thesis") { Study(ticker: ticker, research: data) }
          }
          Section("Member research") { PostRows(filter: ["ticker": ticker]) }
        }
      }
    }.navigationTitle(ticker).navigationBarTitleDisplayMode(.inline).toolbar(
      .visible, for: .navigationBar
    )
    .toolbar {
      Menu {
        if session.active {
          Submit("Save to watchlist") {
            try await session.api.change("watchlist", ["ticker": ticker])
            await session.sync()
            notice = "Saved to watchlist."
          }
          Submit("Remove from watchlist") {
            try await session.api.change("watchlist", ["ticker": ticker], method: "DELETE")
            await session.sync()
            notice = "Removed from watchlist."
          }
        } else {
          Button("Sign in to save") { session.loginSheet = true }
        }
      } label: {
        Label("Watchlist", systemImage: "bookmark")
      }
      ShareLink(item: companyURL(ticker))
    }
  }
}
