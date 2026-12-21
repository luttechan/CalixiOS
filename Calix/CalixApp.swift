import SwiftUI
import UIKit
import WebKit

@main
struct CalixApp: App {
    private struct PairRoute: Identifiable {
        let id = UUID()
        let code: String
        var document: URL? = nil
    }
    @State private var library = CalixLibrary()
    @State private var pair: PairRoute?
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            CalixRoot(library: library)
                .environment(\.locale, Locale(identifier: library.data.preferences.language ?? "ko"))
                #if DEBUG
                .dynamicTypeSize(CalixScreenshot.page == "deadlines-large" ? .accessibility2 : .large)
                #endif
                .onOpenURL { url in
                    guard !library.locked,!library.unavailable,library.data.preferences.hasSchoolProfile else {return}
                    if BoundText.handles(url) {pair=PairRoute(code:"",document:url);return}
                    guard
                          ((url.scheme == "calix-vesper" && url.host == "open" && ["/planner","/calendar","/study"].contains(url.path)) || (try? AuroraPairing(url.absoluteString)) != nil) else { return }
                    pair = PairRoute(code: url.absoluteString)
                }
                .sheet(item: $pair) { route in
                    NavigationStack {
                        Group {
                            if let url=route.document {InterpreterDesk(library:library,initialURL:url)} else {
                            switch URL(string:route.code)?.host == "open" ? URL(string:route.code)?.path ?? "" : "" {
                            case "/planner": StudyDesk(library:library)
                            case "/calendar": CalixCalendar(library:library)
                            case "/study":
                                if library.desk.examStart != nil { ExamDesk(library:library) }
                                else { CalixStudy(library:library) }
                            default: AuroraLinkView(library: library, initialCode: route.code)
                            }
                            }
                        }
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { pair = nil } } }
                    }
                }
                .task {
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("-calix-smoke") { try? MobileExchange.testFixture(); await CalixScreenshot.runSmokeCheck() }
                    if phase == .active { CalixScreenshot.ready("active") }
                    CalixScreenshot.ready("root")
                    await CalixScreenshot.runWireCheck()
                    #endif
                }
                .onChange(of: phase) { _, newPhase in
                    #if DEBUG
                    if newPhase == .active { CalixScreenshot.ready("active") }
                    #endif
                    if newPhase == .background { library.backgrounded(); pair = nil }
                    if newPhase == .active { library.finishFocusIfNeeded(); library.publishWidget(); library.scheduleStudyAlerts() }
                }
        }
    }
}

#if DEBUG
enum CalixScreenshot {
    @MainActor static func runSmokeCheck() async {
        let fixture = """
        {"owner":"13","courses":[{"id":"42","name":"Methods","assignments":[{"id":"canvas:42:assignment:4","title":"New Title","course":"Methods","kind":"과제","done":true,"status":"graded"}],"videos":null,"modulesUnchanged":true,"modulesVerified":true,"modulesValidator":"example"}]}
        """
        let report: String
        do {
            try MenuChecks.test()
            try await PhotoChecks.test()
            try RecallChecks.test()
            try MailChecks.test()
            try SoundChecks.test()
            try SessionChecks.test()
            try DialChecks.test()
            try PrintChecks.test()
            try PlannerChecks.test()
            try AcademicChecks.test()
            try LabChecks.test()
            try StudioChecks.test()
            try TextChecks.test()
            try GalleryChecks.test()
            try CottageChecks.test()
            try ExamChecks.test()
            let snapshot = try CanvasSnapshot.decode(fixture)
            var data = CalixData()
            data.preferences.mainTerm = "검증 학기"
            let originalDue = AuroraCodec.date("2026-11-29T21:30:00+09:00")
            data.events = [
                CalixEvent(id: "canvas:42:assignment:4", title: "Edited", due: originalDue,
                           note: "Keep", remote: true, manualCompletion: false, customTitle: "Edited"),
                CalixEvent(id: "canvas:42:video:8", title: "Cached", kind: .video, remote: true),
            ]
            snapshot.merge(into: &data)
            let assignment = data.events.first { $0.id == "canvas:42:assignment:4" }
            data.preferences.theme = .vesper
            let roundTrip = try JSONDecoder().decode(CalixData.self, from: JSONEncoder().encode(data))
            let valid = data.events.count == 2 && assignment?.title == "Edited" && assignment?.note == "Keep" &&
                originalDue != nil && assignment?.due == originalDue && assignment?.done == false && assignment?.syncStatus == "graded" &&
                data.canvasCourses?["42"]?.term == "검증 학기" && data.moduleValidators?["42"] == "example" &&
                roundTrip.preferences.theme == .vesper
            let aurora = try verifyAurora()
            let schoolLink = try verifyAuroraDeadlineRevisions()
            let profile = try verifyProfile()
            let deadlines = try await verifyCanvasDeadlineTransport()
            let schoolSession = try await verifySchoolSession()
            let now = Date(timeIntervalSince1970: 0)
            let countdown = DeadlineCountdown(due: now, now: now) == .overdue &&
                DeadlineCountdown(due: now.addingTimeInterval(59), now: now) == .underMinute &&
                DeadlineCountdown(due: now.addingTimeInterval(5_459), now: now) == .remaining(minutes: 90)
            let calendar = verifyCalendarMarkers()
            let progress = CanvasSyncProgress(stage: .courses, completed: 0, total: 5, previous: nil, at: 50)
            let measured = CanvasSyncProgress(stage: .courses, completed: 2, total: 5, previous: progress, at: 60)
            let saved = CanvasSyncProgress(stage: .saving, completed: 0, total: 0, previous: measured, at: 72)
            let estimate = measured.remainingSeconds(at: 60) == 15 && measured.remainingSeconds(at: 72) == 5 &&
                measured.remainingSeconds(at: 75) == nil && saved.remainingSeconds(at: 72) == nil
            let timetable = verifyTimetableGrid()
            let actionsReadable = CalixTheme.allCases.allSatisfy { CalixContrast.ratio($0.actionInk, $0.readableAccent) >= 4.5 }
            report = valid && aurora && schoolLink && profile && deadlines && schoolSession && countdown && calendar && estimate && timetable && actionsReadable
                ? "PASS" : "Canvas, Aurora, profile, calendar, or countdown verification failed"
        } catch {
            report = String(describing: error)
        }
        try? report.write(to: URL.documentsDirectory.appendingPathComponent("calix-smoke.txt"), atomically: true, encoding: .utf8)
    }

    private static func verifyCalendarMarkers() -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let start = AuroraCodec.date("2026-11-30T12:00:00Z"),
              let due = AuroraCodec.date("2026-12-02T18:00:00Z") else { return false }
        let data = [CalixEvent(title: "Multi-day fixture", due: due, starts: start), CalixEvent(title: "Undated fixture")]
        let month = CalendarMonth(date: due, events: data, calendar: calendar)
        return month.days.count == 31 && month.markedDays == Set(month.days.prefix(2))
    }

    @MainActor private static func verifySchoolSession() async throws -> Bool {
        let root = "https://canvas.bufs.ac.kr"
        guard let dashboard = URL(string: root + "/"), let login = URL(string: root + "/login/saml"),
              let portal = URL(string: "https://sso.bufs.ac.kr/portal"),
              CanvasBrowser.canVerify(dashboard), !CanvasBrowser.canVerify(login), !CanvasBrowser.canVerify(portal) else { return false }
        let store = WKWebsiteDataStore.nonPersistent()
        let browser = CanvasBrowser(store: store)
        defer { browser.close() }
        let cookieStore = store.httpCookieStore
        for domain in [".bufs.ac.kr", "canvas.bufs.ac.kr", "example.org"] {
            guard let cookie = HTTPCookie(properties: [.domain: domain, .path: "/", .name: "fixture", .value: "test"]) else { return false }
            await cookieStore.setCookie(cookie)
        }
        guard await cookieStore.allCookies().count == 3 else { return false }
        await CanvasBrowser.clearSchoolData(in: store)
        guard await cookieStore.allCookies().map(\.domain) == ["example.org"] else { return false }
        var data = CalixData()
        data.canvasID = "13"
        data.auroraSchoolOwner = "13"
        data.lastSync = .now
        data.events = [CalixEvent(title: "Personal"), CalixEvent(title: "School", remote: true)]
        data.clearSchoolAccount()
        guard data.canvasID == nil, data.auroraSchoolOwner == nil, data.lastSync == nil, data.events.map(\.title) == ["Personal"] else { return false }

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let rootView = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return false }
        _ = browser.progress.begin()
        let host = UIHostingController(rootView: CampusSyncLayer(relay: browser.progress, cancelling: false, cancel: {}) {
            CampusWebView(browser: browser)
        })
        rootView.addChild(host)
        host.view.frame = rootView.view.bounds
        rootView.view.addSubview(host.view)
        host.didMove(toParent: rootView)
        defer {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        browser.view.loadHTMLString("<html><body>Canvas WebKit fixture</body></html>", baseURL: nil)
        try await Task.sleep(for: .milliseconds(200))
        for _ in 0..<40 where browser.view.isLoading { try await Task.sleep(for: .milliseconds(100)) }
        guard browser.view.window != nil, !browser.view.isHidden else { return false }
        let fixture = """
        const fetch = async path => {
            if (path !== "/api/v1/users/self/profile") throw Error("Unexpected school request");
            if (scenario === "redirect") return {type:"opaqueredirect"};
            if (scenario === "network") throw Error("offline");
            if (scenario === "html") return {ok:true,text:async () => "<form>Login</form>"};
            return {ok:true,text:async () => 'while(1);{"id":13}'};
        };
        """
        for (scenario, expected) in [("ready", "13"), ("redirect", "signedOut"), ("html", "signedOut"), ("network", "unavailable")] {
            let value = try await browser.view.callAsyncJavaScript(fixture + "\n" + CanvasBrowser.profileCheck,
                arguments: ["scenario": scenario], in: nil, contentWorld: .page)
            guard (value as? String) == expected else { return false }
        }
        return true
    }

    private static func verifyTimetableGrid() -> Bool {
        let morning = CalixLesson(title: "First", weekday: 2, start: 420, end: 540)
        let overlap = CalixLesson(title: "Second", weekday: 2, start: 480, end: 600)
        let evening = CalixLesson(title: "Evening", weekday: 2, start: 1140, end: 1290)
        let hidden = CalixLesson(title: "Day off", weekday: 7, start: 0, end: 1440)
        let grid = TimetableGridLayout(lessons: [morning, overlap, evening, hidden], offDays: [7])
        return grid.days.contains(7) && grid.slots[7] == nil && grid.start == 420 && grid.end == 1320 &&
            grid.slots[2]?.map(\.lane) == [0, 1, 0] && grid.slots[2]?.map(\.lanes) == [2, 2, 1]
    }

    @MainActor private static func verifyCanvasDeadlineTransport() async throws -> Bool {
        let browser = WKWebView()
        browser.loadHTMLString("<html><body>Canvas deadline fixture</body></html>", baseURL: nil)
        try await Task.sleep(for: .milliseconds(200))
        for _ in 0..<40 where browser.isLoading { try await Task.sleep(for: .milliseconds(100)) }
        let fixture = """
        const origin = "https://canvas.bufs.ac.kr";
        const location = {origin};
        const window = {};
        const anchor = {textContent: "Weekly video", getAttribute: () => "/courses/42/modules/items/71"};
        const item = {querySelector(selector) {
            if (selector.includes("icon")) return {classList: ["movie"]};
            if (selector.includes("left-title")) return anchor;
            if (selector.includes("due_at")) return {textContent: "11월 29일 오후 11:59"};
            return null;
        }};
        const root = {
            getAttribute: key => ({"data-canvas_course_id":"42","data-user_id":"13","data-term":"2026학년도 2학기"})[key],
            querySelectorAll: selector => selector === ".xnmb-module_item-wrapper" ? [item] : [],
        };
        const frame = {
            style: {}, remove() {}, setAttribute() {},
            contentDocument: {URL: origin + "/learningx/lti/modulebuilder", querySelector: () => root, querySelectorAll: () => []},
        };
        const document = {cookie: "", createElement: tag => tag === "template" ? globalThis.document.createElement(tag) : frame,
            documentElement: {appendChild() {}}};
        window[Symbol.for("calix.canvas.modules")] = {collect: async () => ({
            items: [], complete: false, learningx: {present: true, url: origin + "/courses/42/external_tools/9"},
        })};
        const fixtures = {
            "/api/v1/users/self/profile": {id: 13},
            "/api/v1/courses": [{id:42,name:"Course"}],
            "/api/v1/courses/42/modules": [{id:1,items_count:3,items:[
                {type:"Assignment",content_id:6,title:"Module assignment"},
                {type:"Assignment",content_id:7,title:"HTML assignment"},
                {type:"Assignment",content_id:10,title:"Submission fallback"},
            ]}],
            "/api/v1/courses/42/assignments/6": {id:6,course_id:42,name:"Individual assignment",due_at:"2026-12-02T14:59:00Z"},
            "/api/v1/planner/items": [{course_id:42,plannable_id:4,plannable_type:"assignment",
                plannable:{id:4,title:"Assignment",due_at:"2026-11-30T14:59:00Z"}}],
            "/api/v1/calendar_events": [{context_code:"course_42", start_at:"2026-12-01T14:59:00Z",
                assignment:{id:5,course_id:42,name:"Calendar assignment"}}],
        };
        const fetch = async url => {
            if (url.pathname === "/courses/42/assignments") return {ok:true,headers:new Headers(),text:async () =>
                '<a href="/courses/42/assignments/8">Index link</a><a href="/courses/999/assignments/9">Other course</a>'};
            if (url.pathname === "/courses/42/assignments/7") {
                return {ok:true,headers:new Headers(),text:async () => '<div class="assignment-title"><h1>Assignment page</h1></div>' +
                    '<div><span class="timestamp">1791989999</span><span class="due_date_string">10/14/2026</span>' +
                    '<span class="due_time_string">11:59pm</span></div>'};
            }
            if (url.pathname === "/courses/42/assignments/8") {
                return {ok:true,headers:new Headers(),text:async () =>
                    '<h1 class="assignment-title">Alternate page</h1>' +
                    '<time class="assignment-due-date" datetime="2026-12-08T14:59:00Z">Due</time>' +
                    '<time class="unlock-date" datetime="2026-12-01T04:00:00Z">Available from</time>'};
            }
            if (url.pathname === "/api/v1/courses/42/students/submissions") {
                if (url.searchParams.has("include[]")) return {status:403,ok:false};
                return {ok:true,headers:new Headers(),text:async () =>
                    JSON.stringify([{user_id:13,assignment_id:10,cached_due_date:"2026-12-08T14:59:00Z"}])};
            }
            if (url.pathname.startsWith("/learningx/") || /assignment(?:_groups|s)$/.test(url.pathname))
                return {status:403,ok:false};
            return {ok:true,headers:new Headers(),text:async () => JSON.stringify(fixtures[url.pathname] ?? [])};
        };
        """
        let source = try CanvasSnapshot.script()
        let result = try await browser.callAsyncJavaScript(
            fixture + "\n" + source,
            arguments: ["expectedOwner": "13", "includeAttendance": false, "knownModules": [String: String]()],
            in: nil, contentWorld: .page
        )
        guard let json = result as? String else { return false }
        var data = CalixData()
        data.events = [CalixEvent(id: "canvas:42:assignment:5", title: "Previously graded",
                                  done: true, remote: true, syncStatus: "graded")]
        try CanvasSnapshot.decode(json).merge(into: &data)
        data = try JSONDecoder().decode(CalixData.self, from: JSONEncoder().encode(data))
        let assignment = data.events.first { $0.id == "canvas:42:assignment:4" }
        let calendar = data.events.first { $0.id == "canvas:42:assignment:5" }
        let video = data.events.first { $0.id == "canvas:42:video:71" }
        let individual = data.events.first { $0.id == "canvas:42:assignment:6" }
        let html = data.events.first { $0.id == "canvas:42:assignment:7" }
        let index = data.events.first { $0.id == "canvas:42:assignment:8" }
        let submission = data.events.first { $0.id == "canvas:42:assignment:10" }
        return assignment?.due != nil && assignment?.due == AuroraCodec.date("2026-11-30T14:59:00Z") &&
            calendar?.due != nil && calendar?.due == AuroraCodec.date("2026-12-01T14:59:00Z") &&
            calendar?.done == true && calendar?.syncStatus == "graded" &&
            individual?.due == AuroraCodec.date("2026-12-02T14:59:00Z") &&
            html?.due == Date(timeIntervalSince1970: 1_791_989_999) &&
            index?.due == AuroraCodec.date("2026-12-08T14:59:00Z") &&
            submission?.due == index?.due && submission?.deadlineUnconfirmed == false && data.events.count == 7 &&
            video?.due != nil && video?.due == AuroraCodec.date("2026-11-29T14:59:00Z")
    }

    @MainActor private static func verifyProfile() throws -> Bool {
        var data = CalixData()
        guard !data.preferences.hasSchoolProfile,
              !CalixPreferences.validSchoolProfile(department: "학과", studentNumber: "12A4") else { return false }
        data.preferences.department = "예시 학과"
        data.preferences.studentNumber = "00001234"
        data.preferences.nickname = "Vesper Test"
        guard data.preferences.hasSchoolProfile else { return false }
        let encoded = try JSONEncoder().encode(data)
        guard try JSONDecoder().decode(CalixData.self, from: encoded).preferences.studentNumber == "00001234" else { return false }
        var link = AuroraLinkState(workspace: "fixture")
        let offer = AuroraWorkspace.offer(data, link, receipt: "fixture", name: "Vesper")
        let wire = String(decoding: try JSONEncoder().encode(offer), as: UTF8.self)
        guard offer.nickname?.value == "Vesper Test", !wire.contains("00001234"), !wire.contains("department") else { return false }
        let remote = """
        {"records":{},"conflicts":[],"school":[],"attendance":[],"owner":"","mainTerm":"","nickname":"Aurora Test"}
        """
        AuroraWorkspace.apply(try JSONDecoder().decode(AuroraSnapshot.self, from: Data(remote.utf8)), baseline: [:],
                              baselineNickname: "Vesper Test", data: &data, link: &link)
        guard data.preferences.nickname == "Aurora Test", link.nickname?.aurora == "Aurora Test" else { return false }
        let canvas = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48)).image { context in
            context.cgContext.setFillColor(UIColor.systemMint.cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        }
        guard let png = canvas.pngData(), let thumbnail = CalixAvatar.thumbnail(png), UIImage(data: thumbnail) != nil,
              CalixAvatar.thumbnail(Data([0, 1, 2])) == nil else { return false }
        let picture = png.base64EncodedString()
        let payload = """
        {"owner":"13","photo":"\(picture)","courses":[{"id":"42","name":"Seminar","slots":[{"weekday":5,"start":600,"end":660,"room":"D403","online":false}]}]}
        """
        let school = try CanvasSnapshot.decode(payload)
        school.merge(into: &data)
        school.merge(into: &data)
        guard data.visibleLessons.count == 1, data.visibleLessons.first?.room == "D403", data.avatar != nil else { return false }
        let saved = try JSONDecoder().decode(CalixData.self, from: JSONEncoder().encode(data))
        guard saved.avatar == data.avatar, saved.visibleLessons.count == 1 else { return false }
        data.avatar = png
        school.merge(into: &data)
        guard data.avatar == png else { return false }
        return TimetablePalette.all.allSatisfy { palette in
            let surface = UIColor(white: palette.dark ? 0.20 : 0.87, alpha: 1)
            return CalixContrast.ratio(palette.readableAccent, surface) >= 4.5
        } && CalixTheme.allCases.allSatisfy { theme in
            let surface = UIColor(white: theme.forcesDark ? 0.20 : 0.88, alpha: 1)
            return CalixContrast.ratio(CalixContrast.foreground(theme.accentSource, on: surface), surface) >= 4.5
        }
    }

    @MainActor private static func verifyAurora() throws -> Bool {
        let expiry = Int(Date().timeIntervalSince1970) + 90
        let validCode = "calix-vesper://pair?v=2&host=192.168.1.8&port=31410&computer=" +
            "11111111111111111111111111111111&expires=\(expiry)&key=" + String(repeating: "A", count: 43)
        let pair = try AuroraPairing(validCode)
        guard (try? AuroraPairing(validCode.replacingOccurrences(of: "192.168.1.8", with: "8.8.8.8"))) == nil else { return false }
        var data = CalixData()
        data.journals = [CalixJournal(title: "Protected", secret: true)]
        var link = AuroraLinkState(workspace: pair.workspace)
        let smoke = """
        {"records":{"event":{"manual:sample":{"revision":"111","value":{"title":"Aurora","start":"2026-11-27T00:00:00+09:00","due":"2026-11-29T21:30:00+09:00","done":false,"starred":true}}}},"conflicts":[],"school":[],"attendance":[],"owner":"","mainTerm":"2026학년도 2학기","timetableColors":{"base":{"theme":1,"mode":"auto","colors":{},"slots":[]},"terms":{},"presets":{}}}
        """
        let snapshot = try JSONDecoder().decode(AuroraSnapshot.self, from: Data(smoke.utf8))
        AuroraWorkspace.apply(snapshot, baseline: [:], data: &data, link: &link)
        guard data.events.first?.starts != nil, data.events.first?.starred == true,
              data.auroraTimetableColors?.base.theme == 1, data.auroraTimetableColors?.base.palette.dark == false,
              TimetablePalette.all.count == 16,
              AuroraWorkspace.offer(data, link, receipt: "none", name: "Fixture").changes.isEmpty else { return false }
        data.events[0].title = "Edited on Vesper"
        let offer = AuroraWorkspace.offer(data, link, receipt: "none", name: "Fixture")
        guard offer.changes["event"]?["manual:sample"]?.base == "111", offer.changes["journal"] == nil else { return false }
        let changed = """
        {"records":{"event":{"manual:sample":{"revision":"222","value":{"title":"Edited on Aurora"}}}},"conflicts":["event/manual:sample"],"school":[],"attendance":[],"owner":"","mainTerm":"2026학년도 2학기"}
        """
        let conflict = try JSONDecoder().decode(AuroraSnapshot.self, from: Data(changed.utf8))
        let baseline = AuroraWorkspace.collect(data, link)
        AuroraWorkspace.apply(conflict, baseline: baseline, data: &data, link: &link)
        guard data.events[0].title == "Edited on Vesper", link.conflicts == 1,
              link.anchors["event"]?["manual:sample"]?.revision == "111" else { return false }
        let removed = """
        {"records":{"event":{}},"conflicts":[],"school":[],"attendance":[],"owner":"","mainTerm":""}
        """
        let deletion = try JSONDecoder().decode(AuroraSnapshot.self, from: Data(removed.utf8))
        let beforeEdit = AuroraWorkspace.collect(data, link)
        data.events[0].title = "Changed after approval began"
        AuroraWorkspace.apply(deletion, baseline: beforeEdit, data: &data, link: &link)
        guard data.events.count == 1, link.conflicts == 1 else { return false }
        let beforeDelete = AuroraWorkspace.collect(data, link)
        AuroraWorkspace.apply(deletion, baseline: beforeDelete, data: &data, link: &link)
        return data.events.isEmpty && link.anchors["event"]?["manual:sample"] == nil
    }

    @MainActor private static func verifyAuroraDeadlineRevisions() throws -> Bool {
        let key = "canvas:42:assignment:1"
        let old = "2026-12-01T09:00:00Z", desktop = "2026-12-02T09:00:00Z", phone = "2026-12-03T09:00:00Z"
        func snapshot(_ due: String, revised: Bool, conflicts: [String] = [], owner: String = "13") throws -> AuroraSnapshot {
            let school: [[String: Any]] = [[
                "id": key, "course": "Course", "title": "Assignment", "kind": "assignment",
                "due": due, "done": false, "note": "", "completionKnown": false,
            ]]
            var response: [String: Any] = ["records": [:] as [String: Int], "conflicts": conflicts,
                                           "school": school, "attendance": [] as [String],
                                           "owner": owner, "mainTerm": ""]
            if revised { response["schoolRevision"] = 1 }
            return try JSONDecoder().decode(AuroraSnapshot.self, from: JSONSerialization.data(withJSONObject: response))
        }
        var data = CalixData()
        data.canvasID = "13"
        data.events = [CalixEvent(id: key, title: "Assignment", due: AuroraCodec.date(old), done: true, remote: true,
                                  completionKnown: true)]
        var link = AuroraLinkState(workspace: "fixture")
        func apply(_ due: String, revised: Bool, conflicts: [String] = [], baseline: [String: CalixEvent]? = nil) throws {
            let result = try snapshot(due, revised: revised, conflicts: conflicts)
            AuroraWorkspace.apply(result, baseline: [:], baselineSchool: baseline, data: &data, link: &link)
        }
        try apply(desktop, revised: false)
        guard data.events[0].due == AuroraCodec.date(old), data.events[0].done, link.conflicts == 1 else { return false }
        try apply(old, revised: true)
        guard link.schoolDeadlines?[key] == AuroraCodec.date(old) else { return false }
        try apply(desktop, revised: true)
        guard data.events[0].due == AuroraCodec.date(desktop) else { return false }
        let before = AuroraWorkspace.schoolRows(data)
        data.events[0].due = AuroraCodec.date(phone)
        let offer = AuroraWorkspace.offer(data, link, receipt: "fixture", name: "Fixture")
        guard let shared = offer.schoolDueBases?[key], AuroraCodec.date(shared) == AuroraCodec.date(desktop),
              offer.schoolRevision == 1 else { return false }
        try apply(old, revised: true, baseline: before)
        guard link.conflicts == 1, data.events[0].due == AuroraCodec.date(phone) else { return false }
        try apply(phone, revised: true)
        return link.schoolDeadlines?[key] == AuroraCodec.date(phone) && data.events[0].done
    }

    @MainActor static func runWireCheck() async {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-calix-link-wire"), args.indices.contains(index + 1) else { return }
        let report: String
        do {
            let code = try AuroraPairing(args[index + 1], simulatorFixture: true)
            let id = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
            var data = CalixData()
            var link = AuroraLinkState(workspace: code.workspace)
            data.events = [CalixEvent(id: "desktop:manual:fixture-out", title: "Vesper 개강 준비")]
            data.lessons = [CalixLesson(title: "Vesper Seminar", term: "Spring", weekday: 4)]
            data.preferences.mainTerm = "Stale"
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12))
            data.avatar = renderer.image { ctx in
                UIColor.systemRed.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
            }.jpegData(compressionQuality: 0.8)
            let baseline = AuroraWorkspace.collect(data, link)
            let offer = AuroraWorkspace.offer(data, link, receipt: id, name: "Fixture")
            let snapshot = try await AuroraConnection.sync(code, offer: offer)
            AuroraWorkspace.apply(snapshot, baseline: baseline, baselineAvatar: CalixAvatar.digest(data.avatar),
                                  data: &data, link: &link)
            let restored = try JSONDecoder().decode(CalixData.self, from: JSONEncoder().encode(data))
            let echo = AuroraWorkspace.offer(restored, link, receipt: id, name: "Fixture")
            let lesson = restored.lessons.first { $0.title == "Aurora Seminar" }
            let received = restored.avatar.flatMap { UIImage(data: $0) } != nil && echo.avatar == nil
            data.avatar = nil
            let deletion = AuroraWorkspace.offer(data, link, receipt: id, name: "Fixture").avatar
            let confirmed = await AuroraConnection.confirm(code, receipt: id)
            report = snapshot.records["event"]?["manual:fixture"]?.revision == "aurora-fixture"
                && received && deletion?.value == "" && deletion?.base == link.avatarAnchor?.aurora
                && lesson?.weekday == 5 && lesson?.start == 660 && restored.preferences.mainTerm == "Fall" && confirmed
                ? "PASS" : "Unexpected response"
        } catch {
            report = String(describing: error)
        }
        try? report.write(to: URL.documentsDirectory.appendingPathComponent("calix-wire.txt"), atomically: true, encoding: .utf8)
    }

    // Capture starts only after the correct foreground scene and the actual destination are visible.
    static func ready(_ stage: String) {
        guard let page else { return }
        let expected: String
        switch page {
        case "scholar", "plans": expected = "academic"
        case "editor", "pdfindex", "review", "ocr", "export": expected = "document"
        case "garden", "cocoa": expected = "orchard"
        case "assistant-choice": expected = "companion"
        case "closet", "medals", "vista", "atelier", "interior", "loot", "cottage-map", "craft", "forge", "souvenir":
            expected = "room-panel"
        default: expected = "root"
        }
        guard stage == "active" || stage == expected else { return }
        let name = stage == "active" ? "calix-active.txt" : "calix-screen.txt"
        let marker = URL.documentsDirectory.appendingPathComponent(name)
        try? page.write(to: marker, atomically: true, encoding: .utf8)
    }

    static var page: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-calix-screenshot"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    static var tab: Int {
        switch page {
        case "deadlines", "deadlines-light", "deadlines-large": 1
        case "calendar": 2
        case "courses": 3
        case "more", "pins","find","menus-en","menus-ja", "aurora-link", "timetable", "checklist", "grades", "study", "settings", "syncing", "attendance", "journal", "secret", "desk", "trends", "exam", "papers", "epub", "interpreter", "editor", "review", "pdfindex", "orchard", "privacy", "cloud", "cottage", "garden", "atelier", "interior", "loot", "cottage-map", "craft", "forge", "souvenir", "assistant-choice", "cocoa", "paper-setup", "sitting", "omr", "lab-map", "lab-note", "plans", "scholar", "diet", "remedy", "month", "card", "petcard", "clock", "studying", "rest", "radio", "anki", "conflict", "closet", "medals", "vista", "photo", "scan", "shelf", "ocr", "export": 4
        default: 0
        }
    }

    static func seed(now: Date = .now) -> CalixData {
        func due(_ offset: Int) -> Date? {
            let calendar = Calendar.current
            return calendar.date(byAdding: .day, value: offset, to: now).flatMap {
                calendar.date(bySettingHour: 23, minute: 59, second: 59, of: $0)
            }
        }
        var result = CalixData()
        result.preferences.nickname = "Vesper Test"
        if page=="menus-en"{result.preferences.language="en"}
        if page=="menus-ja"{result.preferences.language="ja"}
        result.preferences.department = "컴퓨터공학과"
        result.preferences.studentNumber = "202600001"
        result.preferences.theme = page == "deadlines-light" ? .glacier : .vesper
        if page=="clock" || page=="fruitwatch"{result.clockFace=DialSettings(dial:"orchard")}
        if page=="studying" || page=="rest"{
            var focus=CalixFocus(started:now.addingTimeInterval(-395),seconds:1500)
            focus.task=FocusLabel(mode:"timer",title:"구문론")
            if page=="rest"{focus.transition(.rest,at:now.addingTimeInterval(-86))}
            result.focus=focus
        }
        result.canvasID = "fixture"
        result.lastSync = now
        result.events = [
            CalixEvent(title: "창업 아이디어 정리", course: "기업가정신", due: due(0), starred: true),
            CalixEvent(title: "읽기 자료 요약", course: "아카데믹 영어", due: due(-1)),
            CalixEvent(title: "이번 주 강의 영상", course: "세계문화의 이해", kind: .video, due: due(2)),
            CalixEvent(title: "에세이 개요 작성", course: "아카데믹 영어", due: due(4)),
            CalixEvent(title: "팀 발표 자료 제출", course: "기업가정신", due: due(10)),
            CalixEvent(title: "수업 안내 영상", course: "기업가정신", kind: .video, due: due(-4), done: true),
            CalixEvent(title: "발표 주제 투표", course: "아카데믹 영어", due: due(-4), done: true),
            CalixEvent(title: "강의 복습 영상", course: "세계문화의 이해", kind: .video)
        ]
        result.preferences.mainTerm = "2026학년도 2학기"
        let term = result.preferences.mainTerm
        result.lessons = [
            CalixLesson(title: "기업가정신", term: term, weekday: 2, start: 540, end: 630, room: "D401", lecturer: "오민준"),
            CalixLesson(title: "아카데믹 영어", term: term, weekday: 4, start: 660, end: 750, room: "D302", lecturer: "김민서"),
            CalixLesson(title: "세계문화의 이해", term: term, weekday: 5, start: 780, end: 870, room: "D406", lecturer: "이소연"),
            CalixLesson(title: "국제관계 입문", term: term, online: true),
        ]
        result.tasks = [
            CalixTask(title: "에세이 개요", section: "아카데믹 영어", status: "진행중", due: due(0), role: "초안"),
            CalixTask(title: "발표 자료 분담", section: "기업가정신", status: "계획", due: due(2), role: "자료 조사"),
            CalixTask(title: "팀 회의 요약", section: "기업가정신", done: true, status: "완료", due: due(-1)),
        ]
        result.grades = [
            CalixGrade(title: "기업가정신", term: term, credits: 3, mark: "A+", category: "전공"),
            CalixGrade(title: "아카데믹 영어", term: term, credits: 3, mark: "A", category: "교양"),
            CalixGrade(title: "세계문화의 이해", term: term, credits: 2, mark: "B+", category: "전공"),
        ]
        if page == "attendance" {
            result.attendance = [
                CalixAttendance(id: "demo1", course: "아카데믹 영어", title: "1주차 강의", status: "attendance", date: due(-14)),
                CalixAttendance(id: "demo2", course: "아카데믹 영어", title: "2주차 강의", status: "late", date: due(-7)),
                CalixAttendance(id: "demo3", course: "아카데믹 영어", title: "3주차 강의", status: "attendance", date: due(-1)),
                CalixAttendance(id: "demo4", course: "세계문화의 이해", title: "발표와 토론", status: "excused", date: due(-3))
            ]
        }
        if page == "journal" {
            result.journals = [
                CalixJournal(date: now, title: "발표가 끝났다", body: "연습할 때보다 2분 빨리 끝났다. 다음에는 질문을 한두 개 더 받아도 되겠다."),
                CalixJournal(date: due(-2) ?? now, title: "도서관 창가 자리", body: "해가 짧아졌다. 책을 반쯤 읽었을 때 벌써 바깥이 어두웠다."),
                CalixJournal(date: due(-4) ?? now, title: "첫 모의고사", body: "듣기 마지막 문제는 다시 풀어 보기.")
            ]
        }
        result.focusHistory = [
            CalixFocusRecord(id: UUID(), started: now, seconds: 1500),
            CalixFocusRecord(id: UUID(), started: now.addingTimeInterval(-86400), seconds: 2400),
        ]
        if ["month","petcard","card","study","studying","rest","trends"].contains(page ?? "") {
            for day in 2...28 where day%5 != 1 {
                if let previous=due(-day),let date=Calendar.current.date(bySettingHour:10,minute:0,second:0,of:previous) {
                    result.focusHistory.append(CalixFocusRecord(id:UUID(),started:date,seconds:day*213%8400+454))
                }
            }
        }
        var desk = StudyDeskData()
        desk.records["rewards"] = .map(["earnedTier":.whole(3),"current":.whole(0),"paidBalance":.whole(46),"streak":.whole(5),"stageGrowth":.whole(30),"next":.whole(80),"balance":.whole(46),"pets_left":.whole(3)])
        desk.records["planner"] = .map(["block":.list([.map(["id":.text("b1"),"title":.text("발표 자료 정리"),"day":.text(deskDate(now)),"at":.text("14:00"),"duration":.whole(40),"subject":.text("기업가정신")])])])
        try? LabChecks.fixture(&desk)
        PlannerChecks.fixture(&desk)
        if page=="assistant-choice" || page=="cocoa" { desk.chooseOnThisPhone("gana") }
        if page=="photo" {result.studyPrints=[deskDate(now):(1...4).map{_ in UUID()}]}
        if page=="anki" {
            let forecast:DeskValue = .map(["overdue":.whole(11),"pending":.whole(39),"tomorrow":.whole(33),"ifSkipped":.whole(72)])
            let decks:[DeskValue]=["일본어 어휘","영문법","경제학::중간고사"].enumerated().map{i,label in
                .map(["id":.text(String(i+1)),"name":.text(label),"new":.whole(4),"learning":.whole(2),"review":.whole(13)])
            }
            desk.records["ankiReview"] = .map(["stamp":.text(deskDate(now)+"T19:30"),"decks":.list(decks),"forecast":forecast,"new":.whole(12),"learning":.whole(6),"review":.whole(39)])
        }
        if page=="conflict"{
            for (key,name) in ["memo":"자료 조사 정리","block":"화요일 세미나","research":"문헌 검토","goal":"기출 3회독"].sorted(by:{$0.key<$1.key}){
                desk.conflicts[key+"/fixture"]=DeskEdit(kind:key,id:"fixture",value:["text":.text(name)])
            }
        }
        result.studyDesk = desk
        return result
    }
}
#endif
