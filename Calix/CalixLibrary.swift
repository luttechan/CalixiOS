import WidgetKit
import CryptoKit
import Foundation
import LocalAuthentication
import Observation
import Security
import UserNotifications

struct CalixEvent: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title = ""
    var course = ""
    var kind: EventKind = .assignment
    var due: Date? = nil
    var note = ""
    var done = false
    var starred = false
    var remote = false
    var manualCompletion: Bool? = nil
    var url: URL? = nil
    var feedback: String? = nil
    var seriesID: String? = nil
    var customTitle: String? = nil
    var syncStatus: String? = nil
    var starts: Date? = nil
    var auroraCategory: String? = nil
    var auroraColor: String? = nil
    var deadlineKnown: Bool? = nil
    var completionKnown: Bool? = nil

    var deadlineUnconfirmed: Bool { remote && due == nil && deadlineKnown != true }
}

struct CanvasCourse: Codable, Identifiable {
    var id: String
    var name: String
    var term: String
}

enum EventKind: String, Codable, CaseIterable, Identifiable {
    case assignment = "과제"
    case video = "영상"
    case personal = "개인 일정"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .assignment: "doc.text"
        case .video: "play.rectangle"
        case .personal: "calendar"
        }
    }
}

struct CalixTask: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var section = "기본"
    var done = false
    var status: String?
    var due: Date?
    var note: String?
    var role: String?
    var instructor: String?
    var sourceID: String?
    var auroraCategory: String?
    var auroraStatusColor: String?
}

struct CalixTaskStatus: Codable, Identifiable {
    var name: String
    var tint: String
    var complete: Bool
    var id: String { name }

    static let defaults = [
        Self(name: "계획", tint: "gray", complete: false),
        Self(name: "진행중", tint: "blue", complete: false),
        Self(name: "검토중", tint: "purple", complete: false),
        Self(name: "완료", tint: "green", complete: true),
        Self(name: "취소", tint: "gray", complete: false),
    ]
}

struct CalixLesson: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var term = "기본 학기"
    var weekday = 2
    var start = 540
    var end = 600
    var room = ""
    var lecturer = ""
    var online = false
    var auroraColor: String?
    var auroraCourseID: Int?
}

struct CalixGrade: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var term = "기본 학기"
    var credits = 3.0
    var mark = "A"
    var canvasCourseID: String?
    var category: String?
    var excluded: Bool?
}

struct CalixJournal: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var title = ""
    var body = ""
    var secret = false
    var formatting: [JournalFormat]?
}

struct JournalFormat: Codable {
    var start: Int
    var length: Int
    var bold: Bool
    var italic: Bool
    var color: Int
}

struct CalixFocus: Codable, Identifiable {
    var id = UUID()
    var started = Date()
    var seconds: Int? = 1500
    var endsAt: Date? { seconds.map { started.addingTimeInterval(Double($0)) } }
}

struct CalixFocusRecord: Codable, Identifiable {
    var id: UUID
    var started: Date
    var seconds: Int
}

struct CalixAttendance: Codable, Identifiable {
    var id: String
    var course: String
    var title: String
    var status: String
    var date: Date?
}

enum CalixTheme: String, Codable, Identifiable, CaseIterable {
    case aurora = "오로라", vesper = "베스퍼", glacier = "글레이셔"
    case sky = "스카이", pink = "핑크", mint = "민트", purple = "퍼플", dark = "다크"
    case peach = "피치", amber = "앰버", olive = "올리브", lavender = "라벤더"
    var id: Self { self }
    var forcesDark: Bool { self == .dark || self == .aurora || self == .vesper }
    var secondaryHue: Double {
        switch self {
        case .aurora: 0.73
        case .vesper: 0.56
        case .glacier: 0.46
        default: (hue + 0.13).truncatingRemainder(dividingBy: 1)
        }
    }
    var hue: Double {
        switch self {
        case .aurora: 0.49
        case .vesper: 0.74
        case .glacier: 0.57
        case .sky: 0.59
        case .pink: 0.91
        case .mint: 0.46
        case .purple, .dark: 0.74
        case .peach: 0.04
        case .amber: 0.11
        case .olive: 0.24
        case .lavender: 0.69
        }
    }
}

struct CalixPreferences: Codable {
    var widgetSummary: Bool?
    var studyAlerts: Bool?
    var medicationAlerts: Bool?
    var nickname = ""
    var department: String?
    var studentNumber: String?
    var homeMessage = "오늘의 학습 일정"
    var theme = CalixTheme.vesper
    var language: String?
    var lockOnBackground = false
    var lockTimetable = false
    var notify = false
    var notifyMinutes = 60
    var notifySound = true
    var gradeScale = 4.5
    var mainTerm = "기본 학기"
    var showAttendance = false
    var syncAttendance: Bool? = false
    var urgentMinutes: Int? = 60
    var urgentReminders: Bool? = true
    var standardReminders: Bool? = true
    var standardDays: Int? = 1
    var timetableAppearance: [String: TimetableAppearance]?
    var timetableOffDays: [String: [Int]]?

    var hasSchoolProfile: Bool {
        guard let department, let studentNumber else { return false }
        return Self.validSchoolProfile(department: department, studentNumber: studentNumber)
    }

    static func validSchoolProfile(department: String, studentNumber: String) -> Bool {
        let department = department.trimmed
        let studentNumber = studentNumber.trimmed
        return !department.isEmpty && department.count <= 80 &&
            (4...20).contains(studentNumber.utf8.count) && studentNumber.utf8.allSatisfy { (48...57).contains($0) }
    }

    static func cleanedNickname(_ value: String) -> String {
        let clean = value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        var nickname = ""
        nickname.unicodeScalars.append(contentsOf: clean.prefix(30))
        return nickname.trimmed
    }
}

struct CalixData: Codable {
    var version = 1
    var preferences = CalixPreferences()
    var events: [CalixEvent] = []
    var tasks: [CalixTask] = []
    var taskStatuses: [CalixTaskStatus]?
    var lessons: [CalixLesson] = []
    var grades: [CalixGrade] = []
    var gradeScales: [String: Double]?
    var journals: [CalixJournal] = []
    var focusHistory: [CalixFocusRecord] = []
    var focus: CalixFocus?
    var attendance: [CalixAttendance] = []
    var holidays: [String: String] = [:]
    var offDays: [String: String] = [:]
    var schoolLessons: [CalixLesson]?
    var hiddenSchoolLessons: Set<UUID>?
    var schoolPhotoDigest: String?
    var avatar: Data?

    var visibleLessons: [CalixLesson] {
        let owned = Set(lessons.map(\.id))
        return lessons + (schoolLessons ?? []).filter { lesson in
            !owned.contains(lesson.id) && hiddenSchoolLessons?.contains(lesson.id) != true &&
            !lessons.contains { other in
                (other.auroraCourseID == lesson.auroraCourseID || other.title == lesson.title) &&
                (other.term == lesson.term || lesson.term == "기본 학기") &&
                (other.online && lesson.online || other.weekday == lesson.weekday && other.start == lesson.start && other.end == lesson.end)
            }
        }
    }
    var canvasID: String?
    var moduleValidators: [String: String]?
    var canvasDeadlineRevision: Int?
    var canvasCourses: [String: CanvasCourse]?
    var lastSync: Date?
    var readerShelf: ReaderShelf?
    var scholarNotebook: ScholarNotebook?
    var studyPrints:[String:[UUID]]?
    var clockFace:DialSettings?
    var studyDesk: StudyDeskData?
    var auroraLink: AuroraLinkState?
    var auroraSchoolOwner: String?
    var auroraSchoolEvents: [String]?
    var auroraTimetableColors: AuroraTimetableColors?

    mutating func clearSchoolAccount() {
        schoolLessons = nil
        hiddenSchoolLessons = nil
        if let schoolPhotoDigest, CalixAvatar.digest(avatar) == schoolPhotoDigest { avatar = nil }
        schoolPhotoDigest = nil
        canvasID = nil
        lastSync = nil
        moduleValidators = nil
        canvasDeadlineRevision = nil
        canvasCourses = nil
        auroraSchoolOwner = nil
        auroraSchoolEvents = nil
        auroraLink?.schoolDeadlineOwner = nil
        auroraLink?.schoolDeadlines = nil
        auroraLink?.anchors["canvasEdit"] = nil
        auroraLink?.native["canvasEdit"] = nil
        events.removeAll(where: \.remote)
        attendance.removeAll()
    }

    static func dayKey(_ date: Date) -> String {
        let values = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", values.year ?? 0, values.month ?? 0, values.day ?? 0)
    }
}

@MainActor
@Observable
final class CalixLibrary {
    private(set) var data = CalixData()
    private(set) var unavailable = false
    var locked = false
    var issue: String?
    private let vault = CalixDisk()
    private var studyUpdate: Task<Void,Never>?
    private var notificationUpdate: Task<Void, Never>?

    init() {
        #if DEBUG
        if CalixScreenshot.page != nil { data = CalixScreenshot.seed(); return }
        #endif
        reload()
    }

    func reload() {
        do {
            data = try vault.load()
            locked = data.preferences.lockOnBackground
            unavailable = false
            publishWidget()
            scheduleStudyAlerts()
        } catch {
            unavailable = true
            publishWidget()
            issue = "저장한 데이터를 열지 못했습니다. 기기 잠금을 해제하고 다시 시도하세요."
        }
    }

    @discardableResult
    func update(_ change: (inout CalixData) -> Void) -> Bool {
        guard !unavailable, !locked else { return false }
        var updated = data
        change(&updated)
        #if DEBUG
        if CalixScreenshot.page != nil { data = updated; return true }
        #endif
        do {
            try vault.save(updated)
            let schedulesChanged = updated.preferences.medicationAlerts != data.preferences.medicationAlerts || updated.preferences.lockOnBackground != data.preferences.lockOnBackground || updated.events != data.events || updated.preferences.notify != data.preferences.notify ||
                updated.preferences.notifyMinutes != data.preferences.notifyMinutes || updated.preferences.notifySound != data.preferences.notifySound ||
                updated.preferences.urgentMinutes != data.preferences.urgentMinutes ||
                updated.preferences.urgentReminders != data.preferences.urgentReminders ||
                updated.preferences.standardDays != data.preferences.standardDays ||
                updated.preferences.standardReminders != data.preferences.standardReminders
            if let focus = data.focus, updated.focus?.id != focus.id {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["calix.focus.\(focus.id)"])
            }
            data = updated
            publishWidget()
            scheduleStudyAlerts()
            if schedulesChanged { refreshReminders() }
            return true
        } catch {
            issue = "변경 내용을 저장하지 못했습니다. 기기의 저장 공간과 잠금 상태를 확인하세요."
            return false
        }
    }

    func backgrounded() {
        if data.preferences.lockOnBackground { locked = true }
    }

    func authenticate(_ reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            issue = "iPhone 설정에서 기기 암호를 먼저 설정하세요."
            return false
        }
        do { return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) }
        catch { return false }
    }

    func startFocus(seconds: Int?) {
        guard desk.examStart == nil, data.focus == nil else {issue = "진행 중인 학습을 먼저 종료하세요.";return}
        let focus = CalixFocus(seconds: seconds)
        guard update({ $0.focus = focus }), seconds != nil else { return }
        let sound = data.preferences.notifySound
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true,
                  data.focus?.id == focus.id, let end = focus.endsAt, end > Date() else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "뽀모도로 완료", locale: Locale(identifier: data.preferences.language ?? "ko"))
            if sound { content.sound = .default }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "calix.focus.\(focus.id)", content: content, trigger: trigger))
            if data.focus?.id != focus.id {
                center.removePendingNotificationRequests(withIdentifiers: ["calix.focus.\(focus.id)"])
            }
        }
    }

    func finishFocusIfNeeded(_ now: Date = .now) {
        guard let end = data.focus?.endsAt, end <= now else { return }
        stopFocus(at: end)
    }

    func stopFocus(at date: Date = .now) {
        guard let focus = data.focus else { return }
        let seconds = max(0, Int(date.timeIntervalSince(focus.started)))
        update { draft in
            if seconds > 0 {
                draft.focusHistory.append(CalixFocusRecord(id: focus.id, started: focus.started, seconds: seconds))
            }
            draft.focus = nil
        }
    }

    func setReminders(_ enabled: Bool) async {
        if enabled {
            guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true else {
                issue = "iPhone 설정에서 Calix 알림을 허용하세요."
                return
            }
        }
        update { $0.preferences.notify = enabled }
    }

    func refreshReminders() {
        notificationUpdate?.cancel()
        notificationUpdate = Task {
            let center = UNUserNotificationCenter.current()
            let prefix = "calix.deadline."
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            guard data.preferences.notify else { return }
            let preferences = data.preferences
            let limits: [(String, Double, Bool)]
            if preferences.standardDays == nil && preferences.urgentMinutes == nil &&
                preferences.standardReminders == nil && preferences.urgentReminders == nil {
                limits = [("standard", Double(preferences.notifyMinutes) * 60, false)]
            } else {
                var rules: [(String, Double, Bool)] = []
                if preferences.standardReminders != false {
                    rules.append(("standard", Double(min(365, max(1, preferences.standardDays ?? 1))) * 86400, false))
                }
                if preferences.urgentReminders != false {
                    rules.append(("urgent", Double(min(10080, max(1, preferences.urgentMinutes ?? 60))) * 60, true))
                }
                limits = rules
            }
            let upcoming = data.events.flatMap { event -> [(CalixEvent, Date, String, Bool)] in
                guard !event.done, let due = event.due else { return [] }
                var times = Set<Date>()
                return limits.reversed().compactMap { label, interval, urgent in
                    let fire = due.addingTimeInterval(-interval)
                    guard fire.timeIntervalSinceNow >= 1, times.insert(fire).inserted else { return nil }
                    return (event, fire, label, urgent)
                }
            }.sorted { $0.1 < $1.1 }.prefix(preferences.medicationAlerts==true ? 22:50)
            for (event, fire, rule, urgent) in upcoming {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = urgent ? "긴급 마감" : "마감 알림"
                content.body = preferences.lockOnBackground ? "마감 시간 확인" : event.title
                if data.preferences.notifySound { content.sound = .default }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fire.timeIntervalSinceNow), repeats: false)
                let id = prefix + rule + "." + event.id
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }
}

struct CalixDisk {
    private let service = "io.github.luttechan.calix.ios.storage"
    private let account = "library-v1"

    func file() throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder.appendingPathComponent("calix-library.v1")
    }

    func load() throws -> CalixData {
        let path = try file()
        let bytes: Data
        do { bytes = try Data(contentsOf: path) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return CalixData() }
        let box = try AES.GCM.SealedBox(combined: bytes)
        return try JSONDecoder().decode(CalixData.self, from: AES.GCM.open(box, using: key(create: false)))
    }

    func save(_ data: CalixData) throws {
        let bytes = try JSONEncoder().encode(data)
        let box = try AES.GCM.seal(bytes, using: key(create: true))
        guard let combined = box.combined else { throw CocoaError(.fileWriteUnknown) }
        try combined.write(to: file(), options: [.atomic, .completeFileProtection])
    }

    func key(create: Bool) throws -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        var result: CFTypeRef?
        var request = query
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        request[kSecReturnData as String] = true
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 {
            return SymmetricKey(data: bytes)
        }
        #if DEBUG && targetEnvironment(simulator)
        if status != errSecItemNotFound {throw NSError(domain:"Calix.Test.Keychain.read",code:Int(status))}
        #endif
        guard status == errSecItemNotFound, create else { throw CocoaError(.fileReadNoPermission) }
        let key = SymmetricKey(size: .bits256)
        request = query
        request[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let added=SecItemAdd(request as CFDictionary,nil)
        if added==errSecDuplicateItem{return try self.key(create:false)}
        #if DEBUG && targetEnvironment(simulator)
        if added != errSecSuccess{throw NSError(domain:"Calix.Test.Keychain.write",code:Int(added))}
        #endif
        guard added==errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
        return key
    }
}


extension CalixLibrary {
    func publishWidget() {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:"group.io.github.luttechan.calix.ios") else {return}
        let target = dir.appendingPathComponent("today.json")
        var summary = [String:Int]()
        if !unavailable && data.preferences.widgetSummary == true && !data.preferences.lockOnBackground {
            let calendar = Calendar.current
            summary["updated"] = Int(calendar.startOfDay(for:.now).timeIntervalSince1970)
            summary["seconds"] = data.focusHistory.filter{ calendar.isDateInToday($0.started) }.reduce(0){$0+$1.seconds}
            summary["tasks"] = data.tasks.filter{!$0.done && $0.due.map(calendar.isDateInToday)==true}.count +
                desk.items("block").filter{!$0.yes("done") && $0.field("day")==deskDate(.now)}.count
            summary["events"] = data.events.filter{!$0.done && $0.due.map(calendar.isDateInToday)==true}.count
            if let end=desk.sitting?.end(.now) {summary["end"] = Int(end.timeIntervalSince1970)}
            else if let end = data.focus?.endsAt {summary["end"] = Int(end.timeIntervalSince1970)}
        }
        guard let bytes = try? JSONSerialization.data(withJSONObject:summary,options:.sortedKeys),
              (try? Data(contentsOf:target)) != bytes else {return}
        do {
            try bytes.write(to:target,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
            WidgetCenter.shared.reloadTimelines(ofKind:"CalixToday")
        } catch { if summary.isEmpty {try? FileManager.default.removeItem(at:target)} }
    }
    func scheduleStudyAlerts() {
        studyUpdate?.cancel()
        studyUpdate = Task {
            let center = UNUserNotificationCenter.current()
            let prefix = "calix.study."
            let old = await center.pendingNotificationRequests()
            guard !Task.isCancelled else {return}
            center.removePendingNotificationRequests(withIdentifiers:old.map(\.identifier).filter{$0.hasPrefix(prefix)})
            guard data.preferences.studyAlerts == true || data.preferences.medicationAlerts==true else {return}
            var queue:[(Date,String,String)] = []
            if data.preferences.studyAlerts==true,let session=desk.sitting {queue.append(contentsOf:session.timeline(.now))}
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier:"en_US_POSIX")
            fmt.timeZone=StudyZone.calendar.timeZone
            fmt.dateFormat = "yyyy-MM-dd HH:mm"
            for row in (data.preferences.studyAlerts==true ? desk.items("block"):[]) where !row.yes("done") && !row.field("at").isEmpty {
                if let start = fmt.date(from:row.field("day")+" "+row.field("at")) {
                    queue.append((start,row.field("id"),"학습 계획 시작"))
                }
            }
            let study=Array(queue.filter({$0.0.timeIntervalSinceNow > 1}).sorted(by:{$0.0<$1.0}).prefix(12))
            let pills=data.preferences.medicationAlerts==true ? LifeLog.reminders(desk,privateMode:data.preferences.lockOnBackground,now:.now,limit:40-study.count):[]
            for (date,key,title) in study+pills {
                guard !Task.isCancelled else {return}
                let content = UNMutableNotificationContent()
                content.title = title
                if data.preferences.notifySound && !(key.hasPrefix("exam-") && desk.sitting?.muted==true) {content.sound = .default}
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,date.timeIntervalSinceNow),repeats:false)
                try? await center.add(UNNotificationRequest(identifier:prefix+key,content:content,trigger:trigger))
            }
        }
    }
    func setMedicineAlerts(_ on:Bool) async {
        if on {
            guard (try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) == true else {
                issue = "iPhone 설정에서 Calix 알림을 허용하세요.";return
            }
        }
        update { $0.preferences.medicationAlerts = on }
    }
    func setStudyAlerts(_ on:Bool) async {
        if on {
            guard (try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) == true else {
                issue = "iPhone 설정에서 Calix 알림을 허용하세요.";return
            }
        }
        update { $0.preferences.studyAlerts = on }
    }
}
