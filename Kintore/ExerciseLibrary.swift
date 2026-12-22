import SwiftUI

struct ExerciseLibrary: View {
  @Environment(Log.self) private var log
  @State private var query = ""
  @State private var area: String?
  @State private var now = Date()
  @Environment(\.scenePhase) private var phase

  var body: some View {
    NavigationStack {
      let stats = log.data.exercises(asOf: now)
      let filtered = stats.filter {
        (area == nil || $0.area == area)
          && (query.isEmpty || $0.name.localizedStandardContains(query))
      }
      List {
        if stats.isEmpty && query.isEmpty {
          ContentUnavailableView(
            "まだ記録がありません", systemImage: "dumbbell",
            description: Text("「今日」でセットを記録すると、ここに種目と実施頻度が表示されます。"))
        }
        if query.isEmpty && !stats.isEmpty {
          breakdown(stats)
        }
        if let area {
          Button {
            self.area = nil
          } label: {
            Label("\(area)の絞り込みを解除", systemImage: "xmark.circle.fill")
          }
        }
        rows("直近4週間 · 実施日数順", filtered.filter { $0.recentDays > 0 })
        rows("4週間以上あいている種目", filtered.filter { $0.recentDays == 0 })
        if !query.isEmpty && filtered.isEmpty {
          ContentUnavailableView.search(text: query)
        }
        if query.isEmpty {
          let remaining = Exercises.groups.filter { area == nil || $0.0 == area }
          ForEach(remaining, id: \.0) { group in
            let names = group.1.filter { name in !stats.contains { $0.name == name } }
            if !names.isEmpty {
              Section {
                DisclosureGroup("未記録の種目 · \(group.0)（\(names.count)）") {
                  ForEach(names, id: \.self) { name in
                    NavigationLink(name) { ExerciseGuide(name: name) }
                  }
                }
              }
            }
          }
        }
      }
      .navigationTitle("種目")
      .searchable(
        text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "記録した種目を検索"
      )
      .onAppear { now = Date() }
      .onChange(of: phase) { _, value in if value == .active { now = Date() } }
    }
  }

  private func breakdown(_ stats: [ExerciseStats]) -> some View {
    let groups = Exercises.groups.map(\.0) + (stats.contains { $0.area == "その他" } ? ["その他"] : [])
    let totals = groups.map { group in
      stats.filter { $0.area == group }.reduce(0) { $0 + $1.recentSets }
    }
    return Section {
      ForEach(groups.indices, id: \.self) { index in
        let group = groups[index]
        Button {
          area = area == group ? nil : group
        } label: {
          HStack(spacing: 12) {
            Text(group).foregroundStyle(.primary).frame(minWidth: 68, alignment: .leading)
            ProgressView(value: Double(totals[index]), total: Double(max(1, totals.max() ?? 0)))
              .accessibilityHidden(true)
            Text("\(totals[index])").monospacedDigit()
            if area == group { Image(systemName: "checkmark") }
          }
        }.accessibilityValue("\(totals[index])セット")
      }
    } header: {
      Text("直近4週間のセット数")
    } footer: {
      Text("部位をタップして絞り込み。各種目は主な部位に集計します。種目の詳細から部位を変更できます。")
    }
  }

  @ViewBuilder
  private func rows(_ title: String, _ stats: [ExerciseStats]) -> some View {
    if !stats.isEmpty {
      Section(title) {
        ForEach(stats) { item in
          NavigationLink {
            ExerciseDetail(name: item.name)
          } label: {
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(item.name).font(.headline)
                Spacer()
                Text(item.area).font(.caption).foregroundStyle(.secondary)
              }
              if item.recentDays > 0 {
                Text("\(item.recentDays)日 · \(item.recentSets)セット").foregroundStyle(Color.pine)
              }
              if let last = item.dates.first {
                Text(
                  "最終 \(last.formatted(.dateTime.year().month().day().locale(Locale(identifier: "ja_JP"))))　累計 \(item.dates.count)日"
                )
                .font(.caption).foregroundStyle(.secondary)
              }
            }.padding(.vertical, 3)
          }
        }
      }
    }
  }
}

private struct ExerciseDetail: View {
  @Environment(Log.self) private var log
  let name: String
  var body: some View {
    List {
      AreaPicker(name: name)
      NavigationLink {
        ExerciseGuide(name: name)
      } label: {
        Label("種目のやり方を調べる", systemImage: "sparkles")
      }
      if let goal = log.data.targets[name] {
        LabeledContent("目標", value: goal.label)
      }
      Section("これまでの記録") {
        ForEach(log.data.days.filter { $0.names.contains(name) }) { day in
          NavigationLink {
            Workout(date: day.date)
          } label: {
            VStack(alignment: .leading, spacing: 6) {
              Text(day.date, format: .dateTime.year().month().day().weekday()).font(.headline)
              Text(day.lifts(name).map(\.load.label).joined(separator: " / ")).foregroundStyle(
                .secondary)
            }
          }
        }
      }
    }.navigationTitle(name)
  }
}
