import Charts
import SwiftUI

struct Holdings: View {
  @Environment(Session.self) var session
  @State private var version = 0
  @State private var adding = false
  @State private var submitted = false
  var body: some View {
    Remote(
      key: String(version), fetch: { () -> Portfolio in try await session.api.get("portfolio") }
    ) { data in
      List {
        if data.positions.isEmpty {
          ContentUnavailableView(
            "Start your portfolio", systemImage: "chart.pie",
            description: Text("Add your first holding. Only you can see it."))
          Button("Add a holding") { adding = true }
        } else {
          Allocation(positions: data.positions)
          Section {
            NavigationLink {
              ShowcaseEditor(tickers: Array(Set(data.positions.map(\.ticker))).sorted()) {
                submitted = true
              }
            } label: {
              Label("Create a showcase", systemImage: "square.and.arrow.up")
            }
            if submitted {
              Text("Submitted for review. See Community → Mine for status.").font(.footnote)
            }
          } footer: {
            Text(
              "Your holdings are private. Sharing always requires a separate review and confirmation."
            )
          }
          Section("Private holdings") {
            ForEach(data.positions) { position in
              NavigationLink {
                PositionView(position: position) { version += 1 }
              } label: {
                HStack {
                  VStack(alignment: .leading) {
                    Text(position.ticker).font(.headline)
                    Text(position.companyName).font(.caption).foregroundStyle(.secondary)
                  }
                  Spacer()
                  if let shares = position.shares {
                    Text(shares.formatted() + " shares").font(.subheadline.monospacedDigit())
                  }
                }
              }
            }
          }
        }
      }
    }.navigationTitle("Portfolio").onAppear { version += 1 }
      .toolbar {
        AccountButton()
        Button {
          adding = true
        } label: {
          Label("Add holding", systemImage: "plus")
        }
      }.sheet(isPresented: $adding) {
        NavigationStack { AddPosition { version += 1 } }.environment(session)
      }
  }
}

struct Allocation: View {
  let positions: [Position]
  var body: some View {
    let priced = positions.filter {
      ($0.marketValue ?? 0) > 0 && $0.quote?.asOf != nil && $0.quote?.sourceUrl?.source != nil
    }
    let total = priced.compactMap(\.marketValue).reduce(0, +)
    VStack(alignment: .leading, spacing: 10) {
      Label("PRIVATE PORTFOLIO", systemImage: "lock.fill").font(.caption.bold()).tracking(1)
        .foregroundStyle(.cyan)
      Text("\(positions.count) holdings").font(.title.bold())
      if total > 0 {
        Chart(priced) { position in
          SectorMark(
            angle: .value("Value", position.marketValue ?? 0), innerRadius: .ratio(0.65),
            angularInset: 1.2
          )
          .foregroundStyle(by: .value("Ticker", position.ticker))
        }.chartLegend(.hidden).frame(height: 150)
        Text("Allocation by quoted value · \(priced.count) of \(positions.count) holdings").font(
          .footnote)
        ForEach(priced) { position in
          if let source = position.quote?.sourceUrl?.source, let date = position.quote?.asOf {
            Link(
              "\(position.ticker) · \(((position.marketValue ?? 0)/total).formatted(.percent.precision(.fractionLength(1)))) · \(position.quote?.sourceLabel ?? "Quote") · \(date)",
              destination: source
            ).font(.caption).foregroundStyle(.cyan)
          }
        }
      } else {
        Text("Allocation appears when dated quotes are available.").font(.footnote)
      }
    }.padding(.vertical, 10).foregroundStyle(.white).listRowBackground(Color.navy)
  }
}

struct PositionView: View {
  let position: Position
  let changed: () -> Void
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  @State private var confirm = false
  var body: some View {
    List {
      NavigationLink("Research " + position.ticker) {
        Dossier(ticker: position.ticker, name: position.companyName)
      }
      if let shares = position.shares { LabeledContent("Shares", value: shares.formatted()) }
      if let cost = position.averageCost {
        LabeledContent("Average cost", value: cost.formatted(.currency(code: "USD")))
      }
      if let value = position.marketValue, let quote = position.quote,
        let url = quote.sourceUrl?.source, let date = quote.asOf
      {
        LabeledContent("Market value", value: value.formatted(.currency(code: "USD")))
        Link((quote.sourceLabel ?? "Quote") + " · " + date, destination: url)
      }
      Toggle("Remove this holding and its notes", isOn: $confirm)
      if confirm {
        Submit("Confirm removal") {
          try await session.api.change("portfolio", ["id": position.id], method: "DELETE")
          changed()
          dismiss()
        }
      }
    }.navigationTitle(position.ticker)
  }
}
struct AddPosition: View {
  @Environment(Session.self) private var session
  @Environment(\.dismiss) private var dismiss
  @State private var ticker = ""
  @State private var shares = ""
  @State private var cost = ""
  let changed: () -> Void
  init(symbol: String = "", changed: @escaping () -> Void) {
    _ticker = State(initialValue: symbol)
    self.changed = changed
  }
  var body: some View {
    Form {
      Section("Private holding") {
        TextField("Ticker", text: $ticker).textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
        TextField("Shares", text: $shares).keyboardType(.decimalPad)
        TextField("Average cost in USD (optional)", text: $cost).keyboardType(.decimalPad)
      }
      Submit("Add to portfolio") {
        guard let units = try? Double(shares, format: .number), units.isFinite, units > 0 else {
          throw Problem("Enter a positive number of shares.")
        }
        var fields = ["ticker": ticker.clean.uppercased(), "shares": String(units)]
        if !cost.clean.isEmpty {
          guard let amount = try? Double(cost, format: .number), amount.isFinite, amount >= 0 else {
            throw Problem("Enter a valid cost.")
          }
          fields["averageCost"] = String(amount)
        }
        try await session.api.change("portfolio", fields)
        changed()
        dismiss()
      }.disabled(ticker.clean.isEmpty || shares.clean.isEmpty)
    }.navigationTitle("Add holding").toolbar { Button("Cancel") { dismiss() } }
  }
}
struct ShowcaseEditor: View {
  let tickers: [String]
  let submitted: () -> Void
  @State private var selected = Set<String>()
  @State private var title = "Inside my portfolio"
  @State private var thesis = ""
  @State private var disclosure = ""
  @State private var audience = Showcase.Audience.followers
  @Environment(Session.self) var session
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Section("Select up to 20 companies") {
        ForEach(tickers, id: \.self) { ticker in
          Toggle(
            ticker,
            isOn: Binding(
              get: { selected.contains(ticker) },
              set: { value in
                if value { selected.insert(ticker) } else { selected.remove(ticker) }
              })
          ).disabled(selected.count >= 20 && !selected.contains(ticker))
        }
      }
      Section("Your perspective") {
        TextField("Title", text: $title)
        TextField("Why do you own these businesses?", text: $thesis, axis: .vertical).lineLimit(
          3...10)
        TextField("Disclose conflicts, or write None", text: $disclosure, axis: .vertical)
        Picker("Audience after approval", selection: $audience) {
          Text("Followers").tag(Showcase.Audience.followers)
          Text("Public").tag(Showcase.Audience.everyone)
        }
      }
      let draft = Showcase(
        tickers: selected.sorted(), title: title.clean, body: thesis.clean,
        conflictDisclosure: disclosure.clean, visibility: audience)
      Section("Preview · " + audience.rawValue.capitalized) {
        VStack(alignment: .leading, spacing: 12) {
          Text("@" + session.user).font(.caption.bold()).foregroundStyle(.cyan)
          Text(draft.title).font(.title2.bold())
          Text(draft.tickers.joined(separator: "  •  ")).bold().foregroundStyle(.cyan)
          Text(draft.body)
          Text(draft.positionDisclosure).font(.footnote)
          Text("Conflicts: " + draft.conflictDisclosure).font(.footnote)
        }.padding(.vertical, 10).foregroundStyle(.white).listRowBackground(Color.navy)
      }
      Section {
        Submit("Submit showcase for review") {
          try await session.api.change("publications", draft)
          submitted()
          dismiss()
        }.disabled(
          selected.isEmpty || !(3...180).contains(title.clean.count) || thesis.clean.isEmpty
            || thesis.count > 60000 || !(1...1000).contains(disclosure.clean.count))
      } footer: {
        Text(
          "Only the selected tickers and text above go to reviewers. Your share counts, cost basis and notes stay private unless you type them here. This snapshot won’t update when your portfolio changes."
        )
      }
    }.navigationTitle("Showcase").navigationBarTitleDisplayMode(.inline)
  }
}
