import SwiftUI

extension Color {
  static let pine = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.4, green: 0.9, blue: 0.77, alpha: 1)
        : UIColor(red: 0, green: 0.4, blue: 0.36, alpha: 1)
    })
}

@main struct KintoreApp: App {
  @State private var log = Log()
  var body: some Scene {
    WindowGroup {
      TabView {
        Tab("今日", systemImage: "dumbbell.fill") { Dashboard() }
        Tab("履歴", systemImage: "calendar") { History() }
        Tab("目標", systemImage: "scope") { Goals() }
        Tab("ジム", systemImage: "map") { Commute() }
      }
      .environment(log)
      .tint(.pine)
      .environment(\.locale, Locale(identifier: "ja_JP"))
      .storageAlert(log)
    }
  }
}

extension View {
  func storageAlert(_ log: Log) -> some View {
    alert(
      "記録のエラー", isPresented: Binding(get: { log.error != nil }, set: { if !$0 { log.error = nil } })
    ) {
      Button("閉じる") {}
    } message: {
      Text(log.error ?? "")
    }
  }
}

struct Dashboard: View {
  @State private var recording = false
  @Environment(Log.self) var log
  var body: some View {
    NavigationStack {
      TimelineView(.everyMinute) { context in
        let now = context.date
        let today = log.data.day(now)
        List {
          Section {
            VStack(alignment: .leading, spacing: 18) {
              Text(now, format: .dateTime.month().day().weekday(.wide))
                .font(.headline)
              HStack {
                metric("種目", Double(today?.names.count ?? 0))
                metric("セット", Double(today?.sets.count ?? 0))
                metric("総負荷 kg", today?.volume ?? 0)
              }
              Button {
                recording = true
              } label: {
                Label(today == nil ? "記録を始める" : "記録を続ける", systemImage: "plus.circle.fill")
                  .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
              }
              .buttonStyle(.borderedProminent)
              .foregroundStyle(Color(uiColor: .systemBackground))
              .buttonBorderShape(.roundedRectangle(radius: 16))
            }.padding(.vertical, 10)
          }
          if let today { Summary(day: today, title: "今日の記録") }
          if let last = log.data.days.first(where: { !Calendar.current.isDateInToday($0.date) }) {
            Section("前回のトレーニング") {
              NavigationLink {
                Workout(date: last.date)
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  Text(last.date, format: .dateTime.month().day().weekday())
                    .font(.subheadline).foregroundStyle(.secondary)
                  Text(last.names.joined(separator: "・")).font(.headline)
                  Text("\(last.sets.count)セット　\(last.volume.formatted()) kg")
                }
              }
            }
          } else if today == nil {
            Section("最初のトレーニング") {
              Label(
                "種目を選び、重量と回数を入力します。自重の運動は 0 kg で記録できます。",
                systemImage: "figure.strengthtraining.traditional")
              Label("セットごとに自動保存します。次回は前回の記録を見ながら入力できます。", systemImage: "clock.arrow.circlepath")
            }.font(.subheadline)
          }
        }
      }.navigationTitle("今日").navigationDestination(isPresented: $recording) {
        Workout(date: Date())
      }
    }
  }

  func metric(_ title: String, _ value: Double) -> some View {
    VStack(alignment: .leading) {
      Text(value.formatted()).font(.title.bold()).monospacedDigit().minimumScaleFactor(0.5)
        .lineLimit(1)
      Text(title).font(.caption).foregroundStyle(.secondary)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct Summary: View {
  let day: Day
  let title: String
  var body: some View {
    Section(title) {
      ForEach(day.names, id: \.self) { name in
        VStack(alignment: .leading, spacing: 5) {
          Text(name).font(.headline)
          Text(day.lifts(name).map(\.load.label).joined(separator: "  /  "))
            .font(.subheadline).foregroundStyle(.secondary)
        }
      }
      if !day.memo.isEmpty { Text(day.memo) }
    }
  }
}

struct History: View {
  @Environment(Log.self) var log
  @State private var selected = Date()
  @State private var calendarMode = false
  @State private var query = ""
  private let calendar = Calendar(identifier: .gregorian)
  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        Picker("表示", selection: $calendarMode) {
          Text("リスト").tag(false)
          Text("カレンダー").tag(true)
        }.pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 8)
        if calendarMode {
          calendarList
        } else {
          historySearch
          let results = log.data.days.filter { day in
            query.isEmpty || day.names.contains { $0.localizedStandardContains(query) }
          }
          List(results) { day in
            NavigationLink {
              Workout(date: day.date)
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                Text(day.date, format: .dateTime.year().month().day().weekday()).font(.headline)
                if !day.names.isEmpty { Text(day.names.joined(separator: "・")) }
                Text("\(day.sets.count)セット　\(day.volume.formatted()) kg").font(.subheadline)
                  .foregroundStyle(Color.pine)
                if !day.memo.isEmpty {
                  Text(day.memo).lineLimit(2).font(.caption).foregroundStyle(.secondary)
                }
              }.padding(.vertical, 6)
            }
          }.scrollDismissesKeyboard(.immediately)
            .overlay {
              if results.isEmpty {
                if query.isEmpty {
                  ContentUnavailableView("まだ記録がありません", systemImage: "dumbbell")
                } else {
                  ContentUnavailableView.search(text: query)
                }
              }
            }
        }
      }.navigationTitle("履歴")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          if calendarMode { Button("今日") { selected = Date() } }
          NavigationLink {
            Backup()
          } label: {
            Label("バックアップ", systemImage: "externaldrive")
          }
        }
    }
  }

  private var historySearch: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
      TextField("種目名で履歴を検索", text: $query)
        .submitLabel(.search)
        .autocorrectionDisabled()
      if !query.isEmpty {
        Button {
          query = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }.accessibilityLabel("検索語を消去")
      }
    }
    .padding(.leading, 12)
    .frame(minHeight: 44)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .padding(.bottom, 8)
  }

  private var calendarList: some View {
    List {
      Section {
        let month = calendar.dateInterval(of: .month, for: selected)!.start
        HStack {
          Button("前月", systemImage: "chevron.left") { move(-1) }
          Spacer()
          Text(month, format: .dateTime.year().month()).font(.headline)
          Spacer()
          Button("翌月", systemImage: "chevron.right") { move(1) }
            .disabled(calendar.isDate(month, equalTo: Date(), toGranularity: .month))
        }.buttonStyle(.borderless).labelStyle(.iconOnly)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
          ForEach(Array("日月火水木金土"), id: \.self) {
            Text(String($0)).font(.caption).foregroundStyle(.secondary)
          }
          let offset = calendar.component(.weekday, from: month) - 1
          let count = calendar.range(of: .day, in: .month, for: month)!.count
          ForEach(0..<(count + offset), id: \.self) { index in
            if index < offset {
              Color.clear.frame(height: 1)
            } else {
              cell(calendar.date(byAdding: .day, value: index - offset, to: month)!)
            }
          }
        }.padding(.vertical, 6)
      }
      if let day = log.data.day(selected) {
        Summary(day: day, title: "\(day.sets.count)セット · 総負荷 \(day.volume.formatted()) kg")
      }
      NavigationLink(log.data.day(selected) == nil ? "この日に記録を追加" : "記録を編集") {
        Workout(date: selected)
      }
    }
  }

  func move(_ delta: Int) {
    selected = min(Date(), calendar.date(byAdding: .month, value: delta, to: selected)!)
  }

  func cell(_ date: Date) -> some View {
    let active = calendar.isDate(date, inSameDayAs: selected)
    let recorded = log.data.day(date) != nil
    return Button {
      selected = date
    } label: {
      VStack(spacing: 3) {
        Text(date, format: .dateTime.day()).fontWeight(active ? .bold : .regular)
        Circle().frame(width: 5, height: 5).opacity(recorded ? 1 : 0)
      }.frame(maxWidth: .infinity, minHeight: 40)
        .background(
          active ? Color.pine.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 10))
    }.buttonStyle(.borderless).disabled(date > Date())
      .accessibilityLabel(date.formatted(date: .long, time: .omitted) + (recorded ? " 記録あり" : ""))
      .accessibilityAddTraits(active ? .isSelected : [])
  }
}
