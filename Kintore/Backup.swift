import SwiftUI
import UniformTypeIdentifiers

private struct Archive: FileDocument, Codable {
  static var readableContentTypes: [UTType] { [.json] }
  let classifications: [String: Classification]?
  let days: [Day]
  let targets: [String: Load]

  init(_ data: Journal) {
    classifications = data.classifications
    days = data.days
    targets = data.targets
  }

  init(configuration: ReadConfiguration) throws {
    guard let bytes = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    self = try JSONDecoder().decode(Self.self, from: bytes)
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: try JSONEncoder().encode(self))
  }
}

struct Backup: View {
  @Environment(Log.self) var log
  @State private var exporting = false
  @State private var importing = false
  @State private var pending: Archive?

  var body: some View {
    Form {
      Section {
        LabeledContent("記録日数", value: "\(log.data.days.count)日")
        LabeledContent("目標", value: "\(log.data.targets.count)件")
        Button("ファイルに保存", systemImage: "square.and.arrow.up") { exporting = true }
      } footer: {
        Text("セット、メモ、目標、部位設定をJSON形式で書き出します。自宅とジムの情報は含みません。アプリを削除する前に、アプリの外に保存してください。")
      }
      Section {
        Button("ファイルから復元", systemImage: "square.and.arrow.down") { importing = true }
      } footer: {
        Text("現在の記録・目標・部位設定をバックアップの内容で置き換えます。")
      }
    }.navigationTitle("バックアップ")
      .fileExporter(
        isPresented: $exporting, document: Archive(log.data), contentType: .json,
        defaultFilename: "筋トレ-\(Date.now.ISO8601Format().prefix(10))"
      ) {
        if case .failure(let error) = $0 { log.error = error.localizedDescription }
      }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
        do {
          let url = try result.get()
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
          guard Set(archive.days.map(\.id)).count == archive.days.count,
            archive.days.allSatisfy({ Set($0.sets.map(\.id)).count == $0.sets.count })
          else {
            throw CocoaError(.fileReadCorruptFile)
          }
          pending = archive
        } catch { log.error = "復元できません。\(error.localizedDescription)" }
      }
      .alert(
        "現在の記録を置き換えますか？",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        presenting: pending
      ) { archive in
        Button("復元", role: .destructive) {
          log.update {
            $0.days = archive.days.sorted { $0.date > $1.date }
            $0.targets = archive.targets
            $0.classifications = archive.classifications
          }
        }
        Button("キャンセル", role: .cancel) {}
      } message: { archive in
        Text("\(archive.days.count)日分の記録と\(archive.targets.count)件の目標、部位設定に置き換えます。この操作は取り消せません。")
      }
  }
}
