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
        precondition(log.update {
            $0.save(today)
            $0.save(old)
            $0.targets[name] = target
        })
        let restored = Log(url: url)
        precondition(restored.data.day(Calendar.current.startOfDay(for: now))?.volume == 450)
        precondition(restored.data.previous(name, before: now).first?.id == lift.id)
        precondition(restored.data.targets[name] == target)
        today.sets.removeAll()
        precondition(restored.update { $0.save(today) })
        precondition(Log(url: url).data.days.map(\.id) == [old.id])
        let invalid = Data("broken".utf8)
        try invalid.write(to: url)
        let broken = Log(url: url)
        precondition(!broken.update { $0.save(old) })
        let preserved = try Data(contentsOf: url)
        precondition(preserved == invalid)
        print("Journal tests passed")
    }
}
