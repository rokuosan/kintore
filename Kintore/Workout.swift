import SwiftUI

struct ExercisePicker: View {
  @Environment(Log.self) var log
  @Environment(\.dismiss) var dismiss
  @State private var query = ""
  @State private var guide: String?
  let choose: (String) -> Void
  private let groups = [
    ("胸・肩", ["ベンチプレス", "ダンベルプレス", "腕立て伏せ", "ショルダープレス", "サイドレイズ"]),
    ("背中", ["ラットプルダウン", "懸垂", "シーテッドロー", "デッドリフト"]),
    ("脚・お尻", ["スクワット", "レッグプレス", "レッグカール", "レッグエクステンション", "ヒップスラスト"]),
    ("腕・体幹", ["ダンベルカール", "トライセプスプレスダウン", "クランチ", "レッグレイズ"]),
  ]
  var body: some View {
    NavigationStack {
      let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
      List {
        if !term.isEmpty { Section("入力した種目") { row(term) } }
        let recent = (log.data.days.flatMap(\.names) + log.data.targets.keys.sorted())
          .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        ForEach([("最近の種目・目標", recent)] + groups, id: \.0) { group in
          let names = group.1.filter {
            term.isEmpty || ($0 != term && $0.localizedStandardContains(term))
          }
          if !names.isEmpty {
            Section(group.0) { ForEach(names, id: \.self) { row($0) } }
          }
        }
      }.searchable(
        text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "検索・新しい種目名を入力"
      )
      .navigationDestination(item: $guide) { ExerciseGuide(name: $0) }
      .navigationTitle("種目を選ぶ").navigationBarTitleDisplayMode(.inline)
      .toolbar { Button("閉じる") { dismiss() } }
    }
  }
  func row(_ name: String) -> some View {
    HStack {
      Button {
        choose(name)
        dismiss()
      } label: {
        Text(name).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(.plain)
      Button {
        guide = name
      } label: {
        Image(systemName: "info.circle").frame(width: 38, height: 38)
      }.buttonStyle(.borderless).accessibilityLabel("\(name)を調べる")
    }
  }
}

private struct Entry {
  var weight: String
  var repetitions: String

  init(_ load: Load = Load()) {
    weight = load.kg.formatted(.number.grouping(.never).precision(.fractionLength(0...3)))
    repetitions = String(load.reps)
  }

  var value: Load? {
    guard let kg = Double(weight.replacingOccurrences(of: ",", with: ".")),
      let reps = Int(repetitions),
      (0...9999).contains(kg), (1...9999).contains(reps)
    else { return nil }
    return Load(kg: kg, reps: reps)
  }
}

private struct LoadFields: View {
  @Binding var entry: Entry
  var body: some View {
    HStack {
      Text("重量")
      Spacer()
      TextField("0", text: $entry.weight)
        .keyboardType(.decimalPad).accessibilityLabel("重量 キログラム")
      Text("kg")
      Stepper(
        "重量",
        value: Binding(
          get: { entry.value?.kg ?? 0 }, set: { entry.weight = Entry(Load(kg: $0)).weight }),
        in: 0...9999, step: 2.5
      ).labelsHidden()
    }
    HStack {
      Text("回数")
      Spacer()
      TextField("10", text: $entry.repetitions)
        .keyboardType(.numberPad).accessibilityLabel("回数")
      Text("回")
      Stepper(
        "回数",
        value: Binding(
          get: { Int(entry.repetitions) ?? 1 }, set: { entry.repetitions = String($0) }),
        in: 1...9999
      ).labelsHidden()
    }
  }
}

struct Workout: View {
  @Environment(Log.self) var log
  @Environment(\.dismiss) var dismiss
  let date: Date
  @State private var name = ""
  @State private var entry = Entry()
  @State private var picking = false
  @State private var editing: Lift?
  @State private var pending: Lift?
  @State private var moving = false
  @State private var moved = false
  @State private var memo = ""
  @FocusState private var focused: Bool

  var day: Day { log.data.day(date) ?? Day(date: date) }

  var body: some View {
    List {
      Section {
        Button {
          picking = true
        } label: {
          HStack {
            Label(name.isEmpty ? "種目を選ぶ" : name, systemImage: "dumbbell.fill")
              .font(.headline)
            Spacer()
            Image(systemName: "chevron.up.chevron.down")
          }
        }
        if !name.isEmpty {
          NavigationLink {
            ExerciseGuide(name: name)
          } label: {
            Label("種目のやり方を調べる", systemImage: "sparkles")
          }
          let previous = log.data.previous(name, before: date)
          if !previous.isEmpty {
            Text("前回　" + previous.map(\.load.label).joined(separator: " / "))
              .font(.subheadline).foregroundStyle(.secondary)
          }
          if let target = log.data.targets[name] {
            Label(
              "目標　" + target.label,
              systemImage: entry.value?.meets(target) == true ? "checkmark.seal.fill" : "scope"
            )
            .foregroundStyle(Color.pine)
          }
          LoadFields(entry: $entry)
            .multilineTextAlignment(.trailing).monospacedDigit().focused($focused)
          Button {
            focused = false
            var next = day
            guard let load = entry.value else { return }
            next.sets.append(Lift(name: name, load: load))
            log.update { $0.save(next) }
          } label: {
            Label("\(day.lifts(name).count + 1)セット目を記録", systemImage: "plus")
              .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
          }.buttonStyle(.borderedProminent).disabled(entry.value == nil)
        }
      } footer: {
        Text("自重は 0 kg。数値をタップすると直接入力できます。")
      }
      if let last = day.sets.last, Calendar.current.isDateInToday(date) {
        HStack {
          Label("前のセットから", systemImage: "timer")
          Spacer()
          Text(last.time, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
        }.font(.subheadline)
      }
      ForEach(day.names, id: \.self) { exercise in
        Section {
          let lifts = day.lifts(exercise)
          ForEach(lifts) { lift in
            Button {
              editing = lift
            } label: {
              HStack {
                Text("\((lifts.firstIndex { $0.id == lift.id } ?? 0) + 1)").foregroundStyle(
                  .secondary)
                Text(lift.load.label).monospacedDigit()
                Spacer()
                Image(systemName: "pencil").foregroundStyle(.secondary)
              }
            }.foregroundStyle(.primary)
              .swipeActions { Button("削除", role: .destructive) { pending = lift } }
          }
        } header: {
          Button(exercise) { select(exercise) }
        }
      }
      Section("メモ") {
        TextField("フォームや体調など", text: $memo, axis: .vertical)
          .lineLimit(2...5).focused($focused)
          .onChange(of: memo) { _, value in
            guard value != day.memo else { return }
            var next = day
            next.memo = value
            log.update { $0.save(next) }
          }
      }
    }
    .navigationTitle(
      date.formatted(.dateTime.month().day().weekday().locale(Locale(identifier: "ja_JP")))
    )
    .navigationBarTitleDisplayMode(.inline)
    .scrollDismissesKeyboard(.immediately)
    .toolbar {
      if log.data.day(date) != nil {
        Button("記録日を変更", systemImage: "calendar.badge.clock") { moving = true }
      }
      Button(focused ? "入力完了" : "完了") {
        if focused { focused = false } else { dismiss() }
      }
    }
    .onAppear {
      memo = day.memo
      if name.isEmpty {
        if let last = day.sets.last { select(last.name) } else { picking = true }
      }
    }
    .sheet(isPresented: $moving, onDismiss: { if moved { dismiss() } }) {
      ChangeDate(original: day, destination: date) { moved = true }
    }
    .sheet(isPresented: $picking) { ExercisePicker(choose: select) }
    .sheet(item: $editing) { lift in
      LoadEditor(name: lift.name, load: lift.load) { value in
        var next = day
        guard let index = next.sets.firstIndex(where: { $0.id == lift.id }) else { return false }
        next.sets[index].load = value
        return log.update { $0.save(next) }
      }
    }
    .confirmationDialog(
      "セットを削除しますか？",
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { lift in
      Button("\(lift.name) \(lift.load.label) を削除", role: .destructive) {
        var next = day
        next.sets.removeAll { $0.id == lift.id }
        log.update { $0.save(next) }
      }
    }
  }

  func select(_ exercise: String) {
    name = exercise
    entry = Entry(
      day.lifts(name).last?.load ?? log.data.previous(name, before: date).last?.load ?? Load())
  }
}

struct LoadEditor: View {
  @Environment(\.dismiss) var dismiss
  let name: String
  @State private var entry: Entry
  let save: (Load) -> Bool

  init(name: String, load: Load, save: @escaping (Load) -> Bool) {
    self.name = name
    self._entry = State(initialValue: Entry(load))
    self.save = save
  }
  var body: some View {
    NavigationStack {
      Form {
        LoadFields(entry: $entry).multilineTextAlignment(.trailing)
      }.navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("保存") { if let load = entry.value, save(load) { dismiss() } }.disabled(
              entry.value == nil)
          }
        }
    }.presentationDetents([.medium, .large])
  }
}

struct Goals: View {
  @Environment(Log.self) var log
  @State private var picking = false
  @State private var edit: Lift?
  @State private var selection: Lift?
  var body: some View {
    NavigationStack {
      List {
        Section {
          Button {
            picking = true
          } label: {
            Label("目標を設定", systemImage: "plus.circle.fill")
          }
        } footer: {
          Text("1セットで目標の重量と回数を両方クリアすると達成です。過去の記録も含めます。")
        }
        ForEach(log.data.targets.keys.sorted(), id: \.self) { name in
          if let target = log.data.targets[name] {
            let lifts = log.data.days.flatMap { $0.lifts(name).reversed() }
            let best =
              lifts.map {
                min(
                  1, target.kg == 0 ? 1 : $0.load.kg / target.kg,
                  Double($0.load.reps) / Double(target.reps))
              }.max() ?? 0
            Button {
              edit = Lift(name: name, load: target)
            } label: {
              VStack(alignment: .leading, spacing: 10) {
                HStack {
                  Text(name).font(.headline)
                  Spacer()
                  if best >= 1 {
                    Label("達成", systemImage: "checkmark.seal.fill").foregroundStyle(Color.pine)
                  }
                }
                Text(target.label).font(.title3.bold())
                ProgressView(value: best)
                Text("直近　" + (lifts.first?.load.label ?? "記録なし")).font(.subheadline)
                  .foregroundStyle(.secondary)
              }.padding(.vertical, 6)
            }.foregroundStyle(.primary).swipeActions {
              Button("削除", role: .destructive) { log.update { $0.targets[name] = nil } }
            }
          }
        }
      }.navigationTitle("目標")
        .sheet(
          isPresented: $picking,
          onDismiss: {
            edit = selection
            selection = nil
          }
        ) {
          ExercisePicker { name in
            let last = log.data.days.first { $0.names.contains(name) }?.lifts(name).last
            selection = Lift(name: name, load: log.data.targets[name] ?? last?.load ?? Load())
          }
        }
        .sheet(item: $edit) { item in
          LoadEditor(name: item.name, load: item.load) { value in
            log.update { $0.targets[item.name] = value }
          }
        }
    }
  }
}

private struct ChangeDate: View {
  @Environment(Log.self) var log
  @Environment(\.dismiss) var dismiss
  let original: Day
  @State var destination: Date
  let finish: () -> Void
  @State private var merge = false

  var body: some View {
    NavigationStack {
      Form {
        DatePicker("移動先", selection: $destination, in: ...Date.now, displayedComponents: .date)
          .datePickerStyle(.graphical)
        Text("この日の全セットとメモをまとめて移動します。").font(.footnote)
      }.navigationTitle("記録日を変更").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("移動") {
              if log.data.day(destination) != nil { merge = true } else { move() }
            }.disabled(Calendar.current.isDate(destination, inSameDayAs: original.date))
          }
        }
        .alert("移動先に記録があります", isPresented: $merge) {
          Button("まとめる") { move() }
          Button("キャンセル", role: .cancel) {}
        } message: {
          Text("移動先のセットとメモの末尾に追加します。")
        }
    }
  }

  func move() {
    if log.update({ $0.move(original.id, to: destination) }) {
      finish()
      dismiss()
    }
  }
}
