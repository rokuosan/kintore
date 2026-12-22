import Foundation

@main struct JournalTests {
  static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appending(path: "test.json")
    let log = Log(url: url)
    let now = Date()
    let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
    let name = "スクワット"
    let target = Load(kg: 42.5, reps: 8)
    precondition(!Load(kg: 45, reps: 7).meets(target))
    precondition(!Load(kg: 40, reps: 10).meets(target))
    precondition(target.meets(target))
    let lift = Lift(name: name, load: target)
    let old = Day(date: yesterday, sets: [lift, Lift(name: "懸垂", load: Load())])
    precondition(old.volume == 340)
    var today = Day(date: now, sets: [Lift(name: name, load: Load(kg: 45))])
    precondition(
      log.update {
        $0.save(today)
        $0.save(old)
        $0.targets[name] = target
      })
    let restored = Log(url: url)
    precondition(restored.data.day(Calendar.current.startOfDay(for: now))?.volume == 450)
    precondition(restored.data.previous(name, before: now).first?.id == lift.id)
    precondition(restored.data.targets[name] == target)
    var journal = restored.data
    journal.days[0].memo = "A"
    journal.days[1].memo = "B"
    let earlier = Calendar.current.date(byAdding: .day, value: -2, to: now)!
    journal.move(today.id, to: earlier)
    precondition(journal.days.last?.id == today.id && journal.day(now) == nil)
    journal.move(today.id, to: yesterday)
    precondition(journal.days.count == 1 && journal.days[0].volume == 790)
    precondition(journal.days[0].memo == "B\nA")
    let legacy = Data(#"{"days":[],"targets":{},"walking":false}"#.utf8)
    var upgrade = try JSONDecoder().decode(Journal.self, from: legacy)
    precondition(upgrade.mode == .drive)
    upgrade.travel = .transit
    let decoded = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(upgrade))
    precondition(decoded.mode == .transit)
    today.sets.removeAll()
    precondition(restored.update { $0.save(today) })
    precondition(Log(url: url).data.days.map(\.id) == [old.id])
    let invalid = Data("broken".utf8)
    try invalid.write(to: url)
    let broken = Log(url: url)
    precondition(!broken.update { $0.save(old) })
    let preserved = try Data(contentsOf: url)
    precondition(preserved == invalid)
    var sample = Journal()
    let boundary = Calendar.current.date(byAdding: .day, value: -27, to: now)!
    let prior = Calendar.current.date(byAdding: .day, value: -28, to: now)!
    sample.save(Day(date: now, sets: [lift, lift, Lift(name: "カスタム", load: Load())]))
    sample.save(Day(date: boundary, sets: [lift]))
    sample.save(Day(date: prior, sets: [Lift(name: "懸垂", load: Load())]))
    let stats = sample.exercises(asOf: now)
    precondition(stats.count == 3 && stats[0].name == name)
    precondition(stats[0].recentDays == 2 && stats[0].recentSets == 3)
    precondition(stats[0].area == "脚・お尻" && stats[1].area == "その他")
    precondition(stats[2].recentDays == 0 && stats[2].dates.count == 1)
    precondition(sample.needsClassification("カスタム"))
    precondition(!sample.needsClassification(name))
    sample.classify("カスタム", as: "背中", manual: false)
    precondition(sample.exercises(asOf: now)[1].area == "背中")
    sample.classify("カスタム", as: "腕・体幹", manual: true)
    sample.classify("カスタム", as: "脚・お尻", manual: false)
    let saved = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(sample))
    precondition(saved.classifications?["カスタム"] == Classification(area: "腕・体幹", manual: true))
    sample.classifications?["カスタム"] = nil
    precondition(sample.needsClassification("カスタム"))
    print("Journal tests passed")
  }
}
