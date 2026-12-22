import Foundation
import Observation

struct Load: Codable, Equatable {
  var kg = 0.0
  var reps = 10
  var label: String { "\(kg == 0 ? "自重" : kg.formatted() + " kg") × \(reps)回" }
  func meets(_ target: Load) -> Bool { kg >= target.kg && reps >= target.reps }
}

struct Lift: Identifiable, Codable {
  var id = UUID()
  var name: String
  var load: Load
  var time = Date()
}

struct Day: Identifiable, Codable {
  var id = UUID()
  var date: Date
  var sets: [Lift] = []
  var memo = ""
  var names: [String] {
    sets.map(\.name).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
  }
  var volume: Double { sets.reduce(0) { $0 + $1.load.kg * Double($1.load.reps) } }
  func lifts(_ name: String) -> [Lift] { sets.filter { $0.name == name } }
}

struct Place: Codable, Equatable {
  var title: String
  var latitude: Double
  var longitude: Double
}

enum Travel: String, Codable {
  case walk, drive, transit
}

struct Classification: Codable, Equatable {
  let area: String
  let manual: Bool
}

struct Journal: Codable {
  var classifications: [String: Classification]?

  func area(for name: String) -> String {
    classifications?[name]?.area ?? Exercises.standardArea(name) ?? "その他"
  }

  func needsClassification(_ name: String) -> Bool {
    classifications?[name] == nil && Exercises.standardArea(name) == nil
  }

  mutating func classify(_ name: String, as area: String, manual: Bool) {
    guard Exercises.areas.contains(area), manual || needsClassification(name) else { return }
    if classifications == nil { classifications = [:] }
    classifications?[name] = Classification(area: area, manual: manual)
  }

  var days: [Day] = []
  var targets: [String: Load] = [:]
  var home: Place?
  var gym: Place?
  var walking = true
  var travel: Travel?
  var mode: Travel { travel ?? (walking ? .walk : .drive) }

  func day(_ date: Date) -> Day? {
    days.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
  }

  func previous(_ name: String, before date: Date) -> [Lift] {
    let start = Calendar.current.startOfDay(for: date)
    return days.first { $0.date < start && $0.names.contains(name) }?.lifts(name) ?? []
  }

  mutating func save(_ day: Day) {
    days.removeAll { $0.id == day.id }
    if !day.sets.isEmpty || !day.memo.isEmpty {
      days.append(day)
      days.sort { $0.date > $1.date }
    }
  }
}

@Observable final class Log {
  private(set) var data = Journal()
  var error: String?
  private var readable = true
  private let url: URL

  init(url: URL = URL.applicationSupportDirectory.appending(path: "journal-v1.json")) {
    self.url = url
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      if FileManager.default.fileExists(atPath: url.path) {
        data = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: url))
      }
    } catch {
      readable = false
      self.error = "記録を読み込めません。上書きを防ぐため保存を停止しました。\(error.localizedDescription)"
    }
  }

  @discardableResult
  func update(_ change: (inout Journal) -> Void) -> Bool {
    guard readable else {
      error = "読み込みに失敗したため保存できません。再起動してください。"
      return false
    }
    var next = data
    change(&next)
    do {
      try JSONEncoder().encode(next).write(to: url, options: .atomic)
      data = next
      return true
    } catch {
      self.error = "保存できませんでした。\(error.localizedDescription)"
      return false
    }
  }
}

extension Journal {
  mutating func move(_ id: UUID, to date: Date) {
    guard let index = days.firstIndex(where: { $0.id == id }) else { return }
    var source = days.remove(at: index)
    if var other = day(date) {
      other.sets += source.sets
      other.memo = [other.memo, source.memo].filter { !$0.isEmpty }.joined(separator: "\n")
      save(other)
    } else {
      source.date = date
      save(source)
    }
  }
}

enum Exercises {
  static let areas = groups.map(\.0) + ["その他"]

  static func standardArea(_ name: String) -> String? {
    groups.first { $0.1.contains(name) }?.0
  }

  static let groups = [
    ("胸・肩", ["ベンチプレス", "ダンベルプレス", "腕立て伏せ", "ショルダープレス", "サイドレイズ"]),
    ("背中", ["ラットプルダウン", "懸垂", "シーテッドロー", "デッドリフト"]),
    ("脚・お尻", ["スクワット", "レッグプレス", "レッグカール", "レッグエクステンション", "ヒップスラスト"]),
    ("腕・体幹", ["ダンベルカール", "トライセプスプレスダウン", "クランチ", "レッグレイズ"]),
  ]
}

struct ExerciseStats: Identifiable {
  let name: String
  var id: String { name }
  var dates: [Date] = []
  var recentDays = 0
  var recentSets = 0
  let area: String
}

extension Journal {
  func exercises(asOf now: Date, calendar: Calendar = .current) -> [ExerciseStats] {
    let today = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: -27, to: today)!
    var stats: [String: ExerciseStats] = [:]
    for day in days {
      let date = calendar.startOfDay(for: day.date)
      guard date <= today else { continue }
      for (name, sets) in Dictionary(grouping: day.sets, by: \.name) {
        stats[name, default: ExerciseStats(name: name, area: area(for: name))].dates.append(
          day.date)
        if date >= start {
          stats[name]?.recentDays += 1
          stats[name]?.recentSets += sets.count
        }
      }
    }
    return stats.values.sorted {
      if $0.recentDays != $1.recentDays { return $0.recentDays > $1.recentDays }
      if $0.dates.first != $1.dates.first { return $0.dates[0] > $1.dates[0] }
      return $0.name < $1.name
    }
  }
}
