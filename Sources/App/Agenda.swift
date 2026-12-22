import EventKit
import SwiftUI

/// Today's calendar events (or, when today is empty, those of the nearest later day that has any), read from the Mac's Calendar through EventKit.
/// Google Calendar shows up here once the Google account is added in System Settings ▸ Internet Accounts with Calendars switched on.
final class AgendaModel: ObservableObject {
    static let shared = AgendaModel()
    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date, end: Date
        let allDay: Bool
        let color: Color
    }
    enum Access { case unknown, granted, denied }

    @Published var access = Access.unknown
    @Published var today = [Item]()
    @Published var next = [Item]()
    @Published var nextDay: Date?
    @Published var now = Date()

    private let ek = EKEventStore()
    private var timer: Timer?

    private var isGranted: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        if #available(macOS 14, *) { return s == .fullAccess }
        return s == .authorized
    }

    func start() {
        guard timer == nil else { refresh(); return }
        // Minute tick: dims events that ended and rolls over at midnight.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: ek, queue: .main) { [weak self] _ in self?.refresh() }
        if isGranted { refresh(); return }
        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .notDetermined else { access = .denied; return }
        let done: (Bool, Error?) -> Void = { [weak self] ok, _ in
            DispatchQueue.main.async {
                self?.access = ok ? .granted : .denied
                if ok { self?.refresh() }
            }
        }
        if #available(macOS 14, *) { ek.requestFullAccessToEvents(completion: done) }
        else { ek.requestAccess(to: .event, completion: done) }
    }

    /// Public-holiday calendars (Apple's and Google's) would otherwise always win "nearest event".
    private static func isHoliday(_ c: EKCalendar) -> Bool {
        ["휴일", "holiday"].contains { c.title.localizedCaseInsensitiveContains($0) }
    }

    func refresh() {
        guard isGranted else { if access == .granted { access = .denied }; return }
        access = .granted
        let cal = Calendar.current
        let day0 = cal.startOfDay(for: Date())
        let day1 = cal.date(byAdding: .day, value: 1, to: day0)!
        let horizon = cal.date(byAdding: .year, value: 1, to: day0)!
        let events = ek.events(matching: ek.predicateForEvents(withStart: day0, end: horizon, calendars: nil))
            .filter { !Self.isHoliday($0.calendar) && $0.status != .canceled && $0.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate!) < ($1.isAllDay ? 0 : 1, $1.startDate!) }
        func items(_ from: Date, _ to: Date) -> [Item] {
            events.filter { $0.startDate < to && $0.endDate > from }.map {
                Item(id: ($0.eventIdentifier ?? UUID().uuidString) + "\(from.timeIntervalSince1970)", title: $0.title ?? "(제목 없음)",
                     start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay,
                     color: Color(nsColor: $0.calendar.color ?? .systemPurple))
            }
        }
        today = items(day0, day1)
        nextDay = events.map { $0.startDate! }.filter { $0 >= day1 }.min().map { cal.startOfDay(for: $0) }
        next = nextDay.map { items($0, cal.date(byAdding: .day, value: 1, to: $0)!) } ?? []
        now = Date()
    }
}

/// "오늘 일정" card under the 시간표 memo. Nothing today → says so, and shows the nearest upcoming day.
struct AgendaBox: View {
    @ObservedObject private var model = AgendaModel.shared
    private let maxRows = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("오늘 일정").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(Theme.deep)
            switch model.access {
            case .unknown:
                note("캘린더 접근 허용 창이 떠 있으면 허용을 눌러 주세요.")
            case .denied:
                note("캘린더 접근이 꺼져 있어요. 시스템 설정 ▸ 개인정보 보호 및 보안 ▸ 캘린더에서 TodoBar를 켜 주세요.")
            case .granted:
                if model.today.isEmpty {
                    note("오늘 일정 없음")
                    if let day = model.nextDay { nextPreview(day) }
                } else {
                    rows(model.today, dimPast: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Theme.mist, in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12).padding(.top, 8)
        .onAppear { model.start() }
    }

    private func nextPreview(_ day: Date) -> some View {
        let cal = Calendar.current
        let left = cal.dateComponents([.day], from: cal.startOfDay(for: model.now), to: day).day ?? 0
        return VStack(alignment: .leading, spacing: 5) {
            Text("다음 일정 · \(left == 1 ? "내일" : Self.date.string(from: day)) · D-\(left)")
                .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Theme.deep.opacity(0.85))
                .padding(.top, 3)
            rows(model.next, dimPast: false)
        }
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(Theme.faded).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func rows(_ items: [AgendaModel.Item], dimPast: Bool) -> some View {
        ForEach(items.prefix(maxRows)) { e in
            let past = dimPast && !e.allDay && e.end <= model.now
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Circle().fill(e.color).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1 }
                Text(e.allDay ? "종일" : Self.time.string(from: e.start))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .frame(width: 38, alignment: .leading)
                Text(e.title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
                if !e.allDay {
                    Text("~" + Self.time.string(from: e.end)).font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.faded)
                }
            }
            .foregroundStyle(past ? Theme.faded : Theme.ink)
            .opacity(past ? 0.7 : 1)
        }
        if items.count > maxRows {
            Text("+\(items.count - maxRows)개 더").font(.system(size: 11)).foregroundStyle(Theme.faded)
        }
    }

    private static let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 (E)"
        return f
    }()

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "HH:mm"
        return f
    }()
}
