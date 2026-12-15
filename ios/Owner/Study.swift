import Charts
import SwiftUI

struct StudyEntry: View {
  let ticker: String
  var body: some View {
    Remote(
      key: ticker, fetch: { () -> Research in try await API().get("research", ["ticker": ticker]) }
    ) { data in
      Study(ticker: ticker, research: data)
    }
  }
}

struct Study: View {
  let ticker: String
  let research: Research
  @State private var lesson = 0
  @State private var saved: Int?
  @State private var noteStatus = ""
  @State private var metricID = ""
  @State private var answer: StudyMetric.Direction?
  @State private var included = Set<Citation>()
  @Environment(Session.self) var session
  private let lessons = ["Business", "Numbers", "Debate", "Thesis"]
  private let prompts = [
    "Who pays this company?",
    "What changed in the filings?",
    "What could prove you wrong?",
    "What do you believe, and why?",
  ]
  private var sources: [Citation] {
    included.sorted { ($0.title ?? "") < ($1.title ?? "") }
  }
  var body: some View {
    VStack(spacing: 0) {
      Picker("Lesson", selection: $lesson) {
        ForEach(lessons.indices, id: \.self) { i in Text(lessons[i]).tag(i) }
      }.pickerStyle(.segmented).padding(.horizontal).padding(.top, 8)
      List {
        Section {
          VStack(alignment: .leading, spacing: 12) {
            Text("\(ticker)    /    LESSON \(lesson+1) OF 4").tracking(1.6).font(.caption.bold())
              .foregroundStyle(.cyan)
            Text(prompts[lesson]).font(.system(.title2, design: .serif, weight: .bold))
            ProgressView(value: Double(lesson + 1), total: 4).tint(.cyan)
          }.padding(.vertical, 9).foregroundStyle(.white).listRowBackground(Color.navy)
        }
        if session.active {
          Section("Private notebook") {
            if let saved, saved != lesson { Button("Resume " + lessons[saved]) { lesson = saved } }
            Submit("Save this lesson as a private note") {
              let index = lesson
              try await session.api.change(
                "notebook", LessonMarker(ticker: ticker, index: index, lesson: lessons[index]))
              saved = index
              noteStatus = "Saved to your website notebook. Source selections stay on this screen."
            }
            if !noteStatus.isEmpty { Text(noteStatus).font(.footnote) }
          }
        }
        switch lesson {
        case 0:
          Text(
            "Describe one customer, what they buy and why they might buy again. Check whether the company earns money once per sale or over time."
          )
          claims(["business_model", "revenue_model", "owner_summary"])
        case 1:
          numbers
        case 2:
          Text(
            "Read the strongest argument on each side. Name a result in the next filing that would make you change your mind."
          )
          claims(["bull_case", "bear_case", "thesis_breaker"])
          Section("Valuation") {
            Text(
              "Separate the company’s prospects from the price of its shares. What growth and profit margins would the current price require? What happens if either falls short?"
            )
            Link("Check the company dossier", destination: companyURL(ticker))
          }
        default:
          Section("Evidence you chose") {
            if sources.isEmpty { Text("Go back and add a source, or add a link while writing.") }
            ForEach(sources, id: \.self) { citation in SourceLine(citation: citation) }
          }
          Section("Write your own thesis") {
            Text(
              "Explain how the business earns money. Cite what you observed, separate your assumptions and describe a result that would overturn your case."
            )
            if session.active {
              NavigationLink("Write a thesis") {
                ThesisEditor(draft: ThesisDraft(ticker: ticker, sources: sources)) {}
              }
            } else {
              Button("Sign in to write a thesis") { session.loginSheet = true }
              Text("Your source choices stay in this study while you sign in.").font(.footnote)
                .foregroundStyle(.secondary)
            }
          }
          Section("Compare with other members") { PostRows(filter: ["ticker": ticker]) }
        }
        if lesson < 3 {
          Button {
            lesson += 1
          } label: {
            HStack {
              Text("Next · " + lessons[lesson + 1])
              Spacer()
              Image(systemName: "arrow.right")
            }.font(.headline)
          }
        }
      }.id(lesson).contentMargins(.top, 14, for: .scrollContent)
    }.background(Color(uiColor: .systemGroupedBackground)).navigationTitle("Study the business")
      .task(id: session.user) {
        guard session.active else { return }
        do {
          let data: StudyNotes = try await session.api.get("notebook", ["study": ticker])
          if !Task.isCancelled { saved = data.checkpoint(ticker) }
        } catch { if !Task.isCancelled { noteStatus = "Couldn’t load your saved lesson." } }
      }
      .toolbar(.visible, for: .navigationBar)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        Text("\(included.count) selected").font(.caption.bold()).accessibilityLabel(
          "\(included.count) sources in this study")
      }
  }

  @ViewBuilder func claims(_ sections: [String]) -> some View {
    ForEach(sections, id: \.self) { key in
      let rows = research.claims.filter { $0.section == key }
      Section(key.replacingOccurrences(of: "_", with: " ").capitalized) {
        if rows.isEmpty {
          Text("No published section yet. Look for evidence in the annual report.").foregroundStyle(
            .secondary)
        }
        ForEach(rows) { item in
          VStack(alignment: .leading, spacing: 10) {
            Text(item.claimType.replacingOccurrences(of: "_", with: " ").capitalized).font(
              .caption.bold()
            ).foregroundStyle(Color.ocean)
            Text(item.claim).lineSpacing(3)
            if let link = item.sourceUrl?.source {
              evidence(
                Citation(
                  title: item.sourceTitle ?? "Dossier source", url: link.absoluteString,
                  date: item.evidenceDate, excerpt: nil))
            }
          }.padding(.vertical, 5)
        }
      }
    }
  }

  @ViewBuilder func evidence(_ citation: Citation) -> some View {
    SourceLine(citation: citation)
    Button {
      if included.contains(citation) {
        included.remove(citation)
      } else {
        included.insert(citation)
      }
    } label: {
      Label(
        included.contains(citation) ? "Remove from thesis" : "Add to thesis",
        systemImage: included.contains(citation) ? "checkmark.circle.fill" : "plus.circle")
    }.buttonStyle(.borderless).font(.subheadline.bold())
      .disabled(included.count >= 50 && !included.contains(citation))
  }

  @ViewBuilder var numbers: some View {
    let metrics = StudyMetric.series(research.facts)
    if let metric = metrics.first(where: { $0.id == metricID }) ?? metrics.first {
      Section("Annual reports") {
        Picker(
          "Measure",
          selection: Binding(
            get: { metric.id },
            set: {
              metricID = $0
              answer = nil
            })
        ) {
          ForEach(metrics) { Text($0.title).tag($0.id) }
        }
        Text(metric.definition)
        Chart(metric.facts) { fact in
          BarMark(
            x: .value("Period", String(fact.periodEnd.prefix(4))), y: .value(fact.unit, fact.value)
          )
          .foregroundStyle(
            fact.id == metric.facts.last?.id ? Color.ocean : Color.blue.opacity(0.42)
          )
          .cornerRadius(5)
        }.chartYAxis {
          AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { axis in
            AxisGridLine()
            if let value = axis.as(Double.self) {
              AxisValueLabel { Text(value.formatted(.number.notation(.compactName))) }
            }
          }
        }.chartYAxisLabel(metric.facts.first?.unit ?? "").frame(height: 126).padding(.vertical, 6)
        if let correct = metric.direction, let newest = metric.facts.last {
          let older = metric.facts[metric.facts.count - 2]
          VStack(alignment: .leading, spacing: 10) {
            Text(
              "Compared with \(older.periodEnd), was the figure for \(newest.periodEnd) higher, unchanged or lower?"
            ).font(.headline)
            HStack {
              ForEach(StudyMetric.Direction.allCases, id: \.self) { option in
                Button(option.rawValue) { answer = option }.buttonStyle(.bordered)
                  .tint(answer == option ? Color.primary : Color.ocean)
              }
            }
            if let answer {
              Text(answer == correct ? "Correct" : "Check the figures").font(.headline)
              Text(
                "\(older.amount) → \(newest.amount). The later value was \(correct.rawValue.lowercased())."
              )
              Text(metric.prompt).font(.subheadline).foregroundStyle(.secondary)
            }
          }
        } else {
          Text("Only one comparable annual period is available.")
        }
      }
      Section("Trace the figures") {
        ForEach(metric.facts.reversed()) { fact in
          VStack(alignment: .leading, spacing: 8) {
            Text(fact.amount).font(.headline.monospacedDigit())
            evidence(fact.citation)
          }.padding(.vertical, 4)
        }
      }
    } else {
      Text(
        "No comparable annual series is available here. Open a filing and check the dates, currency and units before comparing figures."
      )
      Link("Open full dossier", destination: companyURL(ticker))
    }
  }
}

struct SourceLine: View {
  let citation: Citation
  var body: some View {
    if let link = citation.link {
      Link(destination: link) {
        VStack(alignment: .leading, spacing: 3) {
          Text(citation.title ?? "View evidence").font(.subheadline.bold())
          Text(
            [link.host, citation.date].compactMap { $0 }.filter { !$0.isEmpty }.joined(
              separator: " · ")
          ).font(.caption)
        }
      }.buttonStyle(.borderless)
    }
  }
}
