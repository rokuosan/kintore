import MapKit
import SwiftUI

extension Place {
  var item: MKMapItem {
    let location = CLLocation(latitude: latitude, longitude: longitude)
    let item: MKMapItem
    if #available(iOS 26, *) {
      item = MKMapItem(location: location, address: nil)
    } else {
      item = MKMapItem(placemark: MKPlacemark(coordinate: location.coordinate))
    }
    item.name = title
    return item
  }
}

private enum Stop: String, Identifiable {
  case home = "自宅"
  case gym = "ジム"
  var id: String { rawValue }
}

private struct Trip: Equatable {
  let home: Place?
  let gym: Place?
  let mode: Travel
  let arrival: Date
  let refresh: Date

  var launchMode: String {
    switch mode {
    case .walk: MKLaunchOptionsDirectionsModeWalking
    case .drive: MKLaunchOptionsDirectionsModeDriving
    case .transit: MKLaunchOptionsDirectionsModeTransit
    }
  }

  func estimate(arriving: Bool) async throws -> MKDirections.ETAResponse {
    let request = MKDirections.Request()
    request.source = home?.item
    request.destination = gym?.item
    request.transportType = mode == .transit ? .transit : mode == .walk ? .walking : .automobile
    if arriving { request.arrivalDate = arrival } else { request.departureDate = Date() }
    return try await MKDirections(request: request).calculateETA()
  }
}

struct Commute: View {
  @Environment(Log.self) var log
  @Environment(\.scenePhase) var phase
  @State private var stop: Stop?
  @State private var arrival = Date().addingTimeInterval(3600)
  @State private var refresh = Date()
  @State private var estimate: MKDirections.ETAResponse?
  @State private var planned: Date?
  @State private var loading = false

  private var trip: Trip {
    Trip(
      home: log.data.home, gym: log.data.gym, mode: log.data.mode, arrival: arrival,
      refresh: refresh)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          location(.home, trip.home)
          location(.gym, trip.gym)
        } footer: {
          Text("登録地点は端末に保存します。検索・経路計算時は Apple マップに問い合わせます。")
        }
        if let home = trip.home, let gym = trip.gym {
          Section {
            Picker(
              "移動手段",
              selection: Binding(
                get: { trip.mode },
                set: { value in
                  log.update { $0.travel = value }
                })
            ) {
              Label("徒歩", systemImage: "figure.walk").tag(Travel.walk)
              Label("車", systemImage: "car.fill").tag(Travel.drive)
              Label("公共交通", systemImage: "tram.fill").tag(Travel.transit)
            }.pickerStyle(.segmented)
            if let estimate {
              time("到着予定", estimate.expectedArrivalDate)
              if trip.mode == .transit {
                time("出発予定", estimate.expectedDepartureDate)
              }
            } else if loading {
              ProgressView()
            } else {
              Text("経路を取得できません。地点や通信状況をご確認ください。")
            }
            Button("マップで経路を開く", systemImage: "arrow.up.right.square") {
              MKMapItem.openMaps(
                with: [home.item, gym.item],
                launchOptions: [
                  MKLaunchOptionsDirectionsModeKey: trip.launchMode
                ])
            }
          } header: {
            Text("今から出発")
          }
          Section {
            DatePicker("到着希望", selection: $arrival, in: Date.now...)
            if let leave = planned {
              time("出発の目安", leave)
              if leave < Date() { Text("希望時刻に間に合わない可能性があります。").foregroundStyle(.orange) }
            }
          } footer: {
            Text(
              trip.mode == .transit
                ? "時刻が表示されない場合は、マップで到着希望時刻を指定してください。乗り換えや運行状況もマップで確認できます。"
                : "所要時間は目安です。指定時刻の予測がない場合は現在の所要時間で計算します。")
          }
        }
      }.navigationTitle("ジムへ")
        .toolbar { Button("再計算", systemImage: "arrow.clockwise") { refresh = Date() } }
        .onChange(of: phase) { _, new in if new == .active { refresh = Date() } }
        .onAppear { refresh = Date() }
        .task {
          while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            if phase == .active { refresh = Date() }
          }
        }
        .task(id: trip) { [trip] in
          estimate = nil
          planned = nil
          guard trip.home != nil, trip.gym != nil else { return }
          loading = true
          do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
          let current = try? await trip.estimate(arriving: false)
          guard !Task.isCancelled else { return }
          estimate = current
          loading = false
          if trip.mode != .walk {
            let future = try? await trip.estimate(arriving: true)
            guard !Task.isCancelled else { return }
            planned = future?.expectedDepartureDate
          }
          if planned == nil, trip.mode != .transit, let current {
            planned = trip.arrival.addingTimeInterval(-current.expectedTravelTime)
          }
        }
        .sheet(item: $stop) { choice in
          SearchPlace(stop: choice) { place in
            log.update {
              if choice == .home { $0.home = place } else { $0.gym = place }
            }
          }
        }
    }
  }

  private func time(_ title: String, _ date: Date) -> some View {
    LabeledContent(title) {
      Text(date, format: .dateTime.month().day().hour().minute()).font(.headline).foregroundStyle(
        Color.pine)
    }
  }

  private func location(_ choice: Stop, _ place: Place?) -> some View {
    Button {
      stop = choice
    } label: {
      LabeledContent(choice.rawValue, value: place?.title ?? "地点を登録")
    }.swipeActions {
      Button("解除", role: .destructive) {
        log.update { if choice == .home { $0.home = nil } else { $0.gym = nil } }
      }
    }
  }
}

private struct SearchPlace: View {
  let stop: Stop
  let save: (Place) -> Bool
  @Environment(\.dismiss) var dismiss
  @State private var query = ""
  @State private var items: [MKMapItem] = []
  @State private var status = ""
  var body: some View {
    NavigationStack {
      List {
        if !status.isEmpty { Text(status).foregroundStyle(.secondary) }
        ForEach(items.indices, id: \.self) { i in
          let item = items[i]
          let place = result(item)
          Button {
            if save(place) { dismiss() }
          } label: {
            VStack(alignment: .leading) {
              Text(place.title)
              Text(address(item)).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }.navigationTitle(stop.rawValue + "を登録")
        .searchable(
          text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "住所・施設名"
        )
        .toolbar { Button("閉じる") { dismiss() } }
        .task(id: query) {
          items = []
          status = ""
          guard !query.isEmpty else { return }
          status = "検索中…"
          do {
            try await Task.sleep(for: .milliseconds(400))
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            let result = try await MKLocalSearch(request: request).start()
            try Task.checkCancellation()
            items = result.mapItems
            status = items.isEmpty ? "該当する地点がありません" : ""
          } catch {
            if !Task.isCancelled { status = "検索できません。住所や施設名を変えてお試しください。" }
          }
        }
    }
  }
  func address(_ item: MKMapItem) -> String {
    if #available(iOS 26, *) { return item.address?.fullAddress ?? "" }
    return item.placemark.title ?? ""
  }
  func result(_ item: MKMapItem) -> Place {
    let coordinate: CLLocationCoordinate2D
    if #available(iOS 26, *) {
      coordinate = item.location.coordinate
    } else {
      coordinate = item.placemark.coordinate
    }
    return Place(
      title: item.name ?? address(item), latitude: coordinate.latitude,
      longitude: coordinate.longitude)
  }
}
