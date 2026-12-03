import SwiftUI
import WebKit

struct CanvasSyncProgress {
    enum Stage: String {
        case preparing, courses, planner, calendar, saving
    }

    let stage: Stage
    let completed: Int
    let total: Int
    let startedAt: TimeInterval
    let estimatedEnd: TimeInterval?

    init(stage: Stage, completed: Int, total: Int, previous: Self?, at now: TimeInterval) {
        self.stage = stage
        self.completed = completed
        self.total = total
        startedAt = previous?.stage == stage ? (previous?.startedAt ?? now) : now
        if completed > 0 && completed < total {
            let elapsed = now - startedAt
            let remaining = elapsed / Double(completed) * Double(total - completed)
            estimatedEnd = now + remaining
        } else {
            estimatedEnd = nil
        }
    }

    func remainingSeconds(at now: TimeInterval) -> Int? {
        guard let estimatedEnd, estimatedEnd > now else { return nil }
        return max(5, Int(ceil((estimatedEnd - now) / 5)) * 5)
    }
}

@MainActor
final class CanvasProgressRelay: NSObject, ObservableObject, WKScriptMessageHandler {
    static let handler = "calixSyncProgress"
    @Published private(set) var progress: CanvasSyncProgress?
    private var runID: String?

    func begin() -> String {
        let id = UUID().uuidString
        runID = id
        progress = CanvasSyncProgress(stage: .preparing, completed: 0, total: 0, previous: nil,
                                      at: ProcessInfo.processInfo.systemUptime)
        return id
    }

    func end() {
        runID = nil
        progress = nil
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https", origin.host == "canvas.bufs.ac.kr",
              origin.port == 0 || origin.port == 443,
              let values = message.body as? [String: Any], let runID, values["run"] as? String == runID,
              let name = values["stage"] as? String, let stage = CanvasSyncProgress.Stage(rawValue: name),
              let completed = values["completed"] as? Int, let total = values["total"] as? Int,
              (0...180).contains(total), (0...total).contains(completed) else { return }
        progress = CanvasSyncProgress(stage: stage, completed: completed, total: total, previous: progress,
                                      at: ProcessInfo.processInfo.systemUptime)
    }
}

@MainActor
final class CanvasBrowser: NSObject, WKNavigationDelegate, WKUIDelegate {
    enum Session: Equatable {
        case opening, signIn, checking, ready(String), unavailable
    }

    static let startURL = URL(string: "https://canvas.bufs.ac.kr/login")!
    private static let browsers = NSHashTable<CanvasBrowser>.weakObjects()
    private static var cleaning: Task<Void, Never>?
    let view: WKWebView
    let progress = CanvasProgressRelay()
    var onSession: ((Session) -> Void)?
    private var verification: Task<Void, Never>?

    init(store: WKWebsiteDataStore? = nil) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store ?? .default()
        view = WKWebView(frame: .zero, configuration: config)
        super.init()
        view.configuration.userContentController.add(progress, name: CanvasProgressRelay.handler)
        view.navigationDelegate = self
        view.uiDelegate = self
        Self.browsers.add(self)
    }

    func open() {
        view.load(URLRequest(url: Self.startURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    nonisolated static func isCampus(_ url: URL) -> Bool {
        guard url.scheme == "https", url.port == nil || url.port == 443,
              url.user == nil, url.password == nil, let host = url.host else { return false }
        return isCampusDomain(host)
    }

    nonisolated static func isCampusDomain(_ value: String) -> Bool {
        let host = value.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return host == "bufs.ac.kr" || host.hasSuffix(".bufs.ac.kr")
    }

    static func canVerify(_ url: URL) -> Bool {
        guard isCampus(url), url.host == startURL.host else { return false }
        let route = url.path.lowercased()
        return !["/login", "/logout", "/auth", "/saml", "/oauth2"].contains {
            route == $0 || route.hasPrefix($0 + "/")
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false && url.absoluteString == "about:blank" { return .allow }
        return Self.isCampus(url) ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, Self.isCampus(url) { webView.load(navigationAction.request) }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        checkSession()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        verification?.cancel()
        onSession?(.opening)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationFailed(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationFailed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        verification?.cancel()
        onSession?(.unavailable)
    }

    private func navigationFailed(_ error: Error) {
        let failure = error as NSError
        if failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled { return }
        verification?.cancel()
        onSession?(.unavailable)
    }

    func checkSession() {
        verification?.cancel()
        guard let url = view.url, Self.canVerify(url) else {
            onSession?(.signIn)
            return
        }
        onSession?(.checking)
        verification = Task { [weak self] in
            guard let self else { return }
            let result = try? await view.callAsyncJavaScript(Self.profileCheck, arguments: [:], in: nil, contentWorld: .page)
            guard !Task.isCancelled else { return }
            let status = result as? String
            if let status, status.range(of: "^[1-9][0-9]{0,18}$", options: .regularExpression) != nil {
                onSession?(.ready(status))
            } else {
                onSession?(status == "signedOut" ? .signIn : .unavailable)
            }
        }
    }

    static let profileCheck = """
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 6500);
        try {
            const response = await fetch("/api/v1/users/self/profile", {
                credentials: "same-origin", redirect: "manual", cache: "no-store",
                headers: {Accept: "application/json"}, signal: controller.signal
            });
            if (response.type === "opaqueredirect" || response.status === 401 || response.status === 403)
                return "signedOut";
            if (!response.ok) return "unavailable";
            const text = (await response.text()).trimStart();
            if (text.startsWith("<")) return "signedOut";
            const profile = JSON.parse(text.replace(/^while\\s*\\(\\s*1\\s*\\)\\s*;/, ""));
            const id = String(profile?.id ?? "");
            return /^[1-9][0-9]{0,18}$/.test(id) ? id : "signedOut";
        } catch { return "unavailable"; }
        finally { clearTimeout(timer); }
        """

    func close() {
        verification?.cancel()
        progress.end()
        onSession = nil
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
        view.loadHTMLString("", baseURL: nil)
        Self.browsers.remove(self)
    }

    static func waitForCleanup() async {
        await cleaning?.value
    }

    static func clearSession() async {
        if let cleaning { await cleaning.value; return }
        for browser in browsers.allObjects { browser.close() }
        let task = Task { await clearSchoolData(in: .default()) }
        cleaning = task
        await task.value
        cleaning = nil
    }

    static func clearSchoolData(in store: WKWebsiteDataStore) async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let storedRecords: [WKWebsiteDataRecord] = await withCheckedContinuation { continuation in
            store.fetchDataRecords(ofTypes: types) { continuation.resume(returning: $0) }
        }
        let records = storedRecords.filter { isCampusDomain($0.displayName) }
        if !records.isEmpty { await store.removeData(ofTypes: types, for: records) }
        let cookies = store.httpCookieStore
        for cookie in await cookies.allCookies() where isCampusDomain(cookie.domain) {
            await cookies.deleteCookie(cookie)
        }
    }
}

struct CampusWebView: UIViewRepresentable {
    let browser: CanvasBrowser
    func makeUIView(context: Context) -> WKWebView { browser.view }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct CampusSyncLayer<Page: View>: View {
    let relay: CanvasProgressRelay?
    let cancelling: Bool
    let cancel: () -> Void
    @ViewBuilder let page: Page

    var body: some View {
        ZStack {
            page
                .allowsHitTesting(relay == nil)
                .accessibilityHidden(relay != nil)
            if let relay {
                CampusSyncStatus(relay: relay, cancel: cancel)
                    .disabled(cancelling)
            }
        }
    }
}

struct CampusSyncStatus: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.vesperTheme) private var theme
    @ObservedObject var relay: CanvasProgressRelay
    let cancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 76, height: 76)
                    .background(theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 24))
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("동기화 중").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text("화면을 전환하지 마십시오. 동기화중입니다.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let progress = relay.progress {
                    VStack(alignment: .leading, spacing: 12) {
                        stageLabel(progress).font(.subheadline.weight(.semibold))
                        if progress.total == 0 {
                            ProgressView().controlSize(.small)
                        } else {
                            ProgressView(value: Double(progress.completed), total: Double(progress.total))
                                .tint(theme.accent)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: progress.completed)
                            TimelineView(.periodic(from: .now, by: 1)) { _ in
                                estimateLabel(progress).font(.footnote.monospacedDigit())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .vesperSurface(featured: true)
                }
                Button(action: cancel) {
                    Text("중단").font(.body.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 44)
                }
                .buttonStyle(VesperPressStyle())
                .background(.primary.opacity(0.08), in: Capsule())
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .padding(.horizontal, 24)
            .padding(.vertical, 42)
            .frame(maxWidth: 400)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { VesperBackdrop(theme: theme).ignoresSafeArea() }
    }

    private func stageLabel(_ progress: CanvasSyncProgress) -> Text {
        switch progress.stage {
        case .preparing: Text("과목 목록 확인 중")
        case .courses: Text("과목 \(progress.completed) / \(progress.total)")
        case .planner: Text("플래너 확인 중")
        case .calendar: Text("달력 확인 중")
        case .saving: Text("일정 저장 중")
        }
    }

    private func estimateLabel(_ progress: CanvasSyncProgress) -> Text {
        guard let seconds = progress.remainingSeconds(at: ProcessInfo.processInfo.systemUptime) else {
            return progress.completed == 0 ? Text("예상 시간 계산 중") : Text("학교 응답 대기 중")
        }
        if seconds < 60 { return Text("약 \(seconds)초 남음") }
        let duration = DeadlineCountdown.duration(minutes: Int(ceil(Double(seconds) / 60)), locale: locale)
        return Text("약 \(duration) 남음")
    }
}

struct CalixCanvas: View {
    let library: CalixLibrary
    @State private var browser: CanvasBrowser?
    @State private var syncTask: Task<Void, Never>?
    @State private var session = CanvasBrowser.Session.opening
    @State private var cancelling = false
    @State private var message = ""
    @State private var report: SyncReport?

    private struct SyncReport {
        let assignments: Int
        let datedAssignments: Int
        let assignmentErrors: Int
        let videoErrors: Int
        let deadline: CanvasSnapshot.DeadlineReport?
    }

    var body: some View {
        CampusSyncLayer(relay: syncTask == nil ? nil : browser?.progress, cancelling: cancelling, cancel: cancel) {
            campusPage
        }
        .navigationTitle("학교 동기화")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(syncTask != nil)
        .toolbar(syncTask == nil ? .automatic : .hidden, for: .tabBar)
        .task {
            guard browser == nil else { return }
            await CanvasBrowser.waitForCleanup()
            guard !Task.isCancelled, browser == nil else { return }
            let campus = CanvasBrowser()
            campus.onSession = { [weak campus] value in
                guard let campus, browser === campus else { return }
                session = value
            }
            browser = campus
            campus.open()
        }
        .onDisappear {
            syncTask?.cancel()
            syncTask = nil
            cancelling = false
            browser?.close()
            browser = nil
        }
    }

    private var campusPage: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                sessionControls
                if !message.isEmpty { Text(LocalizedStringKey(message)).font(.subheadline) }
                if message.isEmpty, let time = library.data.lastSync {
                    Text("최근 동기화 \(time.formatted(.dateTime.month().day().hour().minute()))").font(.caption).foregroundStyle(.secondary)
                }
                if let report {
                    DisclosureGroup("조회 결과") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("과제 \(report.assignments)개")
                            Text("과제 마감일 \(report.datedAssignments)개 확인")
                            Text("과제 목록 응답 오류 \(report.assignmentErrors)과목")
                            Text("영상 응답 오류 \(report.videoErrors)과목")
                            if let deadline = report.deadline {
                                LabeledContent {
                                    Text(Self.status(deadline.planner)) + Text(verbatim: ", ") + Text("반영 \(deadline.plannerUsed)개")
                                } label: { Text("Canvas 플래너") }
                                LabeledContent {
                                    Text(Self.status(deadline.calendar)) + Text(verbatim: ", ") + Text("반영 \(deadline.calendarUsed)개")
                                } label: { Text("Canvas 달력") }
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(uiColor: .systemBackground))
            if let browser { CampusWebView(browser: browser) } else { ProgressView().frame(maxHeight: .infinity) }
        }
    }

    @ViewBuilder private var sessionControls: some View {
        switch session {
        case .opening:
            ProgressView("학교 화면 여는 중")
        case .checking:
            ProgressView("로그인 확인 중")
        case .signIn:
            Label("학교 계정으로 로그인", systemImage: "person.crop.circle")
                .font(.subheadline.weight(.medium))
            if let url = browser?.view.url, CanvasBrowser.canVerify(url) {
                Button("학교 화면 다시 열기") { browser?.open() }
            }
        case .ready:
            ViewThatFits(in: .horizontal) {
                HStack {
                    Label("학교 계정 연결됨", systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button("동기화", action: sync).buttonStyle(VesperPrimaryAction())
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("학교 계정 연결됨", systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.medium))
                    Button("동기화", action: sync).buttonStyle(VesperPrimaryAction())
                }
            }
        case .unavailable:
            Button("학교 화면 다시 열기") { message = ""; browser?.open() }
                .buttonStyle(VesperPrimaryAction())
        }
    }

    private func cancel() {
        guard let syncTask, !cancelling else { return }
        cancelling = true
        syncTask.cancel()
        browser?.view.reload()
    }

    private func sync() {
        guard syncTask == nil, let browser, case .ready(let owner) = session, !browser.view.isLoading else { return }
        guard (library.data.canvasID ?? library.data.auroraSchoolOwner).map({ $0 == owner }) != false else {
            message = "현재 계정과 다릅니다. 설정에서 먼저 로그아웃하세요."
            return
        }
        browser.view.endEditing(true)
        syncTask = Task {
            message = ""
            report = nil
            let runID = browser.progress.begin()
            defer {
                browser.progress.end()
                if self.browser === browser {
                    syncTask = nil
                    cancelling = false
                }
            }
            do {
                let script = try CanvasSnapshot.script()
                let includeAttendance = library.data.preferences.syncAttendance ?? library.data.preferences.showAttendance
                let arguments: [String: Any] = [
                    "expectedOwner": owner,
                    "knownModules": library.data.canvasID == nil || library.data.canvasDeadlineRevision != CanvasSnapshot.deadlineRevision
                        ? [:] : (library.data.moduleValidators ?? [:]),
                    "includeAttendance": includeAttendance,
                    "progressRunID": runID
                ]
                let result = try await browser.view.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .page)
                try Task.checkCancellation()
                guard let value = result as? String, value.utf8.count < 20_000_000 else { throw CocoaError(.fileReadCorruptFile) }
                let resultData = try CanvasSnapshot.decode(value)
                guard self.browser === browser, resultData.owner == owner else {
                    message = "현재 계정과 다릅니다. 설정에서 먼저 로그아웃하세요."
                    return
                }
                let partial = resultData.courses.filter {
                    $0.assignments == nil || Self.failed($0.assignmentSource) || $0.modulesPartial == true ||
                        ($0.videos == nil && $0.modulesUnchanged != true) ||
                        (includeAttendance && $0.attendance == nil)
                }.count
                let incoming = resultData.courses.flatMap { ($0.assignments ?? []) + ($0.videos ?? []) }
                let dated = incoming.filter { $0.due != nil }.count
                let unconfirmed = incoming.filter { $0.due == nil && $0.dueKnown != true }.count
                let received = incoming.count
                if library.update({ resultData.merge(into: &$0) }) {
                    let assignments = resultData.courses.flatMap { $0.assignments ?? [] }
                    report = SyncReport(
                        assignments: assignments.count,
                        datedAssignments: assignments.filter { $0.due != nil }.count,
                        assignmentErrors: resultData.courses.filter { Self.failed($0.assignmentSource) }.count,
                        videoErrors: resultData.courses.filter { Self.failed($0.videoSource) }.count,
                        deadline: resultData.deadlineReport
                    )
                    var summary = "과제 \(assignments.count)개, 전체 일정 \(received)개, 기한 \(dated)개 확인"
                    if unconfirmed > 0 { summary += ", 기한 미확인 \(unconfirmed)개" }
                    if partial > 0 { summary += "\n일부 자료를 읽지 못한 과목 \(partial)개" }
                    message = summary
                }
            } catch {
                guard self.browser === browser else { return }
                let details = (error as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String ?? String(describing: error)
                if Task.isCancelled { message = "동기화를 중단했습니다." }
                else if details.contains("ACCOUNT_CHANGED") { message = "현재 계정과 다릅니다. 설정에서 먼저 로그아웃하세요." }
                else if details.contains("AUTH_REQUIRED") {
                    message = "학교 로그인 세션이 끝났습니다. 다시 로그인하세요."
                    browser.open()
                } else { message = "학교 데이터를 읽지 못했습니다. 다시 시도하세요." }
            }
        }
    }

    private static func failed(_ code: String?) -> Bool {
        ["auth", "timeout", "network", "response", "partial"].contains(code ?? "")
    }

    private static func status(_ code: String) -> LocalizedStringKey {
        switch code {
        case "ok": "조회 완료"
        case "partial": "일부 조회"
        case "empty": "자료 없음"
        case "auth": "접근 권한 오류"
        case "timeout": "응답 시간 초과"
        case "network": "연결 오류"
        case "skipped": "조회 생략"
        default: "응답 오류"
        }
    }
}

struct CanvasSnapshot: Decodable {
    static let deadlineRevision = 4
    static func script() throws -> String {
        let files = ["CanvasModules", "CanvasSync"]
        return try files.map { file in
            guard let path = Bundle.main.url(forResource: file, withExtension: "js") else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            return try String(contentsOf: path, encoding: .utf8)
        }.joined(separator: "\n")
    }
    static func decode(_ json: String) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            guard let date = AuroraCodec.date(value) else { throw CocoaError(.fileReadCorruptFile) }
            return date
        }
        return try decoder.decode(Self.self, from: Data(json.utf8))
    }
    struct Slot: Decodable {
        let weekday, start, end: Int
        let room: String
        let online: Bool
    }
    let photo: String?
    struct Course: Decodable {
        let slots: [Slot]?
        let id: String
        let name: String
        let assignments: [Row]?
        let videos: [Row]?
        let attendance: [CalixAttendance]?
        let modulesUnchanged: Bool?
        let modulesVerified: Bool?
        let modulesValidator: String?
        let modulesPartial: Bool?
        let assignmentSource: String?
        let videoSource: String?
    }

    struct Row: Decodable {
        let id: String
        let title: String
        let course: String
        let kind: EventKind
        let due: Date?
        let dueKnown: Bool?
        let done: Bool
        let completionKnown: Bool?
        let url: URL?
        let feedback: String?
        let status: String?

        func event(previous: CalixEvent?) -> CalixEvent {
            let preserveCompletion = status == "unverified" || completionKnown == false
            return CalixEvent(id: id, title: previous?.customTitle ?? title, course: course, kind: kind,
                       due: dueKnown == true ? due : (due ?? previous?.due), note: previous?.note ?? "",
                       done: previous?.manualCompletion ?? (preserveCompletion ? (previous?.done ?? done) : done),
                       starred: previous?.starred ?? false, remote: true,
                       manualCompletion: previous?.manualCompletion, url: url.flatMap { CanvasBrowser.isCampus($0) ? $0 : nil },
                       feedback: feedback ?? previous?.feedback, customTitle: previous?.customTitle,
                       syncStatus: completionKnown == false ? (previous?.syncStatus ?? status) : status,
                       deadlineKnown: due != nil || dueKnown == true || previous?.deadlineKnown == true,
                       completionKnown: preserveCompletion ? previous?.completionKnown : (completionKnown ?? (done ? true : nil)))
        }
    }

    let owner: String
    let courses: [Course]
    struct DeadlineReport: Decodable {
        let planner: String
        let plannerUsed: Int
        let calendar: String
        let calendarUsed: Int
    }
    let deadlineReport: DeadlineReport?

    @MainActor func merge(into data: inout CalixData) {
        if let previous = data.auroraSchoolOwner, previous != owner {
            let ids = Set(data.auroraSchoolEvents ?? [])
            data.events.removeAll { $0.remote && ids.contains($0.id) }
            if data.canvasID == nil { data.attendance.removeAll() }
            data.auroraSchoolEvents = nil
            data.auroraSchoolOwner = nil
        }
        var events = Dictionary(data.events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var attendance = Dictionary(data.attendance.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var validators = data.canvasDeadlineRevision == Self.deadlineRevision ? (data.moduleValidators ?? [:]) : [:]
        var registered = data.canvasCourses ?? [:]
        let existingPhoto = CalixAvatar.digest(data.avatar)
        if (data.schoolPhotoDigest == existingPhoto || data.schoolPhotoDigest == nil && data.avatar == nil),
           let photo, photo.utf8.count <= 2_666_670, let bytes = Data(base64Encoded: photo),
           let thumbnail = CalixAvatar.thumbnail(bytes) {
            data.avatar = thumbnail
            data.schoolPhotoDigest = CalixAvatar.digest(thumbnail)
        }
        var schoolLessons = data.schoolLessons ?? []
        for course in courses {
            if let courseID = Int(course.id), let slots = course.slots {
                let term = registered[course.id]?.term ?? data.preferences.mainTerm
                schoolLessons.removeAll { $0.auroraCourseID == courseID }
                for slot in slots where (1...7).contains(slot.weekday) && (0..<1440).contains(slot.start) && (1..<1440).contains(slot.end) && slot.start < slot.end {
                    let key = "school:\(owner):\(courseID):\(slot.weekday):\(slot.start):\(slot.end):\(slot.online)"
                    schoolLessons.append(CalixLesson(id: AuroraWorkspace.uuid(key), title: course.name, term: term,
                        weekday: slot.weekday, start: slot.start, end: slot.end, room: slot.room, online: slot.online, auroraCourseID: courseID))
                }
            }
            registered[course.id] = CanvasCourse(id: course.id, name: course.name, term: registered[course.id]?.term ?? data.preferences.mainTerm)
            if course.modulesVerified == true { validators[course.id] = course.modulesValidator }
            for row in (course.assignments ?? []) + (course.videos ?? []) { events[row.id] = row.event(previous: events[row.id]) }
            if let rows = course.attendance {
                attendance = attendance.filter { !$0.key.hasPrefix("lesson:\(course.id):") && !$0.key.hasPrefix("item:\(course.id):") }
                for row in rows { attendance[row.id] = row }
            }
        }
        data.events = events.values.sorted { $0.id < $1.id }
        data.attendance = attendance.values.sorted { $0.id < $1.id }
        let active = Set(courses.map(\.id))
        data.moduleValidators = validators.filter { active.contains($0.key) }
        data.canvasDeadlineRevision = Self.deadlineRevision
        data.schoolLessons = schoolLessons
        data.canvasCourses = registered
        data.canvasID = owner
        if courses.isEmpty || courses.contains(where: { $0.assignments != nil || $0.modulesVerified == true || $0.attendance != nil }) {
            data.lastSync = .now
        }
    }
}
