import CryptoKit
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct CalixMore: View {
    let library: CalixLibrary

    var body: some View {
        #if DEBUG
        switch CalixScreenshot.page {
        case "aurora-link": AuroraLinkView(library: library)
        case "timetable": CalixTimetable(library: library)
        case "checklist": CalixChecklist(library: library)
        case "grades": CalixGrades(library: library)
        case "attendance": CalixAttendanceList(library: library)
        case "journal": CalixDiary(library: library, secret: false)
        case "secret": CalixDiary(library: library, secret: true)
        case "desk": StudyDesk(library: library)
        case "clock":DialStudio(library:library)
        case "month": ProgressMonth(library:library)
        case "card":RecordStudio(library:library)
        case "petcard":RecordStudio(library:library,orchard:true)
        case "diet": DailyMealDesk(library:library,date:.now)
        case "remedy": RemedyDesk(library:library,date:.now)
        case "trends": StudyTrends(library: library)
        case "exam","paper-setup","sitting","omr": ExamDesk(library: library)
        case "plans":AcademicDesk(library:library,mode:.plans)
        case "scholar":AcademicDesk(library:library,mode:.scholar)
        case "papers","lab-map","lab-note": PaperDesk(library: library)
        case "interpreter", "editor", "review", "pdfindex": InterpreterDesk(library:library)
        case "assistant-choice":AssistantChoice(library:library)
        case "orchard","garden","cocoa": CottageDesk(library:library,garden:true)
        case "cottage","loot","atelier","cottage-map","craft","forge","interior","souvenir": CottageDesk(library:library)
        case "cloud": MobileCloudView(library: library)
        case "study": CalixStudy(library: library)
        case "settings": CalixSettings(library: library)
        case "syncing": CampusSyncPreview()
        default: workspace
        }
        #else
        workspace
        #endif
    }

    private var workspace: some View {
        VesperPage {
            group("학습") {
                destination("시간표", "rectangle.split.3x3") { CalixTimetable(library: library) }
                Divider().padding(.leading, 55)
                destination("수강신청 계획표", "rectangle.grid.3x2") { EnrollmentAccess(library:library) }
                Divider().padding(.leading, 55)
                destination("체크리스트", "checklist") { CalixChecklist(library: library) }
                Divider().padding(.leading, 55)
                destination("학점 계산기", "graduationcap") { CalixGrades(library: library) }
                if library.data.preferences.showAttendance {
                    Divider().padding(.leading, 55)
                    destination("출결", "checkmark.seal") { CalixAttendanceList(library: library) }
                }
                Divider().padding(.leading, 55)
                destination("학교 동기화", "arrow.triangle.2.circlepath") { CalixCanvas(library: library) }
            }
            group("학습 도구") {
                destination("플래너", "book.pages") { StudyDesk(library: library) }
                Divider().padding(.leading, 55)
                destination("기록 카드", "square.on.square") { RecordStudio(library:library) }
                destination("학습 통계", "chart.bar.xaxis") { StudyTrends(library: library) }
                Divider().padding(.leading, 55)
                destination("실전 모의고사", "timer.square") { ExamDesk(library: library) }
                Divider().padding(.leading, 55)
            }
            group("연구") {
                destination("연구실", "books.vertical") { PaperDesk(library: library) }
                Divider().padding(.leading, 55)
                destination("Calix Scholar", "function") {AcademicDesk(library:library,mode:.scholar)}
                Divider().padding(.leading, 55)
                destination("Calix Interpreter", "doc.richtext") { InterpreterDesk(library:library) }
            }
            group("별빛 과수원") {
                destination("별빛 과수원", "leaf") { CottageDesk(library:library,garden:true) }
                Divider().padding(.leading, 55)
                destination("소꿉집", "house") { CottageDesk(library:library) }
            }
            group("기록") {
                destination("집중 타이머", "timer") { CalixStudy(library: library) }
                Divider().padding(.leading, 55)
                destination("일기장", "book.closed") { CalixDiary(library: library, secret: false) }
                Divider().padding(.leading, 55)
                destination("비밀 일기", "lock.doc") { CalixDiary(library: library, secret: true) }
            }
            group("Calix") {
                destination("CalixCloud", "icloud") { MobileCloudView(library: library) }
                Divider().padding(.leading, 55)
                destination("Aurora 연동", "laptopcomputer.and.iphone") { AuroraLinkView(library: library) }
                Divider().padding(.leading, 55)
                destination("설정", "gearshape") { CalixSettings(library: library) }
                if library.data.preferences.lockOnBackground {
                    Divider().padding(.leading, 55)
                    Button { library.locked = true } label: { Label("지금 잠금", systemImage: "lock").padding(14) }
                }
            }
        }
        .navigationTitle("더 보기")
    }

    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VesperSection(title: title) { VStack(spacing: 0, content: content).vesperSurface() }
    }

    private func destination<Content: View>(_ title: LocalizedStringKey, _ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationLink(destination: content) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 33, height: 33)
                    .foregroundStyle(library.data.preferences.theme.accent)
                    .background(library.data.preferences.theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(VesperPressStyle())
    }
}

#if DEBUG
private struct CampusSyncPreview: View {
    @StateObject private var relay = CanvasProgressRelay()

    var body: some View {
        CampusSyncStatus(relay: relay, cancel: {})
            .navigationTitle("학교 동기화")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .onAppear { _ = relay.begin() }
    }
}
#endif

private struct CalixAttendanceList: View {
    let library: CalixLibrary
    @State private var filter: String?
    private let labels = ["attendance": "출석", "late": "지각", "absent": "결석", "excused": "공결", "none": "미확인"]

    var body: some View {
        let groups = Dictionary(grouping: library.data.attendance, by: \.course)
        let names = groups.keys.sorted()
        List {
            if names.isEmpty {
                ContentUnavailableView("출결 기록이 없습니다", systemImage: "checkmark.seal")
            } else {
                Picker("과목", selection: $filter) {
                    Text("전체").tag(nil as String?)
                    ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                }
                ForEach(names.filter { filter == nil || filter == $0 }, id: \.self) { course in
                    Section(course) {
                        ForEach(groups[course, default: []].sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }) { row in
                            LabeledContent {
                                Text(LocalizedStringKey(labels[row.status] ?? "미확인")).font(.subheadline.weight(.semibold))
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(row.title)
                                    if let date = row.date { Text(date.formatted(.dateTime.month().day())).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .vesperListBackground()
        .navigationTitle("출결")
    }
}

private struct CalixDiary: View {
    let library: CalixLibrary
    let secret: Bool
    @Environment(\.scenePhase) private var phase
    @State private var access = false
    @State private var editing: CalixJournal?
    @State private var search = ""

    var body: some View {
        let title = secret ? "비밀 일기" : "일기장"
        Group {
            if secret && !access {
                ProtectedView(library: library, title: title, access: $access)
            } else {
                let entries = library.data.journals.filter {
                    $0.secret == secret && (search.isEmpty || "\($0.title) \($0.body)".localizedCaseInsensitiveContains(search))
                }.sorted { $0.date > $1.date }
                List {
                    ForEach(entries) { entry in
                        Button { editing = entry } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Group { if entry.title.isEmpty { Text("제목 없음") } else { Text(verbatim: entry.title) } }.foregroundStyle(.primary)
                                Text(entry.date.formatted(.dateTime.year().month().day())).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions { Button("삭제", role: .destructive) { library.update { $0.journals.removeAll { $0.id == entry.id } } } }
                    }
                    if entries.isEmpty {
                        if search.isEmpty { ContentUnavailableView("일기가 없습니다", systemImage: "book.closed") }
                        else { ContentUnavailableView.search(text: search) }
                    }
                }
                .searchable(text: $search, prompt: "일기 검색")
                .toolbar { Button { editing = CalixJournal(secret: secret) } label: { Label("일기 작성", systemImage: "square.and.pencil") } }
            }
        }
        .vesperListBackground()
        .navigationTitle(LocalizedStringKey(title))
        .onChange(of: phase) { _, value in if value == .background && secret { access = false; editing = nil; search = "" } }
        .sheet(item: $editing) { entry in
            EditForm(title: title, initial: entry, valid: { !$0.title.trimmed.isEmpty || !$0.body.trimmed.isEmpty }) { item in
                DatePicker("날짜", selection: item.date, displayedComponents: .date)
                TextField("제목", text: item.title)
                JournalEditor(entry: item)
            } save: { entry in
                library.update { $0.journals.replace(entry) }
            }
        }
    }
}

private struct JournalEditor: View {
    @Binding var entry: CalixJournal
    @State private var selection: (UUID, Edit)?

    enum Edit { case bold, italic, color(Int) }
    static let colors: [UIColor] = [
        .label, .systemBlue, .systemPurple, .systemPink, .systemTeal,
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { selection = (UUID(), .bold) } label: { Image(systemName: "bold") }
                    .accessibilityLabel("굵게")
                Button { selection = (UUID(), .italic) } label: { Image(systemName: "italic") }
                    .accessibilityLabel("기울임")
                Menu {
                    ForEach(Array(["기본", "파랑", "보라", "분홍", "청록"].enumerated()), id: \.offset) { pair in
                        Button(pair.element) { selection = (UUID(), .color(pair.offset)) }
                    }
                } label: { Label("글자 색", systemImage: "paintpalette") }
            }.buttonStyle(.borderless)
            JournalTextArea(entry: $entry, edit: selection).frame(minHeight: 220)
        }
    }
}

private struct JournalTextArea: UIViewRepresentable {
    @Binding var entry: CalixJournal
    let edit: (UUID, JournalEditor.Edit)?

    func makeCoordinator() -> Coordinator { Coordinator(entry: $entry) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.accessibilityLabel = "일기 본문"
        let body = NSMutableAttributedString(string: entry.body, attributes: attributes(bold: false, italic: false, color: 0))
        for run in entry.formatting ?? [] where run.start >= 0 && run.length > 0 {
            guard run.start <= body.length, run.length <= body.length - run.start else { continue }
            body.addAttributes(attributes(bold: run.bold, italic: run.italic, color: run.color),
                               range: NSRange(location: run.start, length: run.length))
        }
        view.attributedText = body
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.entry = $entry
        guard let (id, command) = edit, id != context.coordinator.lastEdit else { return }
        context.coordinator.lastEdit = id
        let range = view.selectedRange
        var style = view.typingAttributes
        if range.length > 0, range.location < view.textStorage.length {
            style = view.textStorage.attributes(at: range.location, effectiveRange: nil)
        }
        let font = style[.font] as? UIFont ?? UIFont.preferredFont(forTextStyle: .body)
        var traits = font.fontDescriptor.symbolicTraits
        switch command {
        case .bold: traits.formSymmetricDifference(.traitBold)
        case .italic: traits.formSymmetricDifference(.traitItalic)
        case .color(let index): style[.foregroundColor] = JournalEditor.colors[index]
        }
        if let descriptor = font.fontDescriptor.withSymbolicTraits(traits) {
            style[.font] = UIFont(descriptor: descriptor, size: font.pointSize)
        }
        if range.length > 0 {
            view.textStorage.addAttributes(style, range: range)
            let coordinator = context.coordinator
            Task { @MainActor in coordinator.textViewDidChange(view) }
        } else {
            view.typingAttributes = style
        }
    }

    private func attributes(bold: Bool, italic: Bool, color: Int) -> [NSAttributedString.Key: Any] {
        let base = UIFont.preferredFont(forTextStyle: .body)
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let font = base.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: base.pointSize) } ?? base
        let ink = JournalEditor.colors.indices.contains(color) ? JournalEditor.colors[color] : .label
        return [.font: font, .foregroundColor: ink]
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var entry: Binding<CalixJournal>
        var lastEdit: UUID?
        init(entry: Binding<CalixJournal>) { self.entry = entry }

        func textViewDidChange(_ textView: UITextView) {
            let body = textView.textStorage
            var styles: [JournalFormat] = []
            body.enumerateAttributes(in: NSRange(location: 0, length: body.length)) { values, span, _ in
                let traits = (values[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []
                let color = (values[.foregroundColor] as? UIColor).flatMap { JournalEditor.colors.firstIndex(of: $0) } ?? 0
                let bold = traits.contains(.traitBold)
                let italic = traits.contains(.traitItalic)
                if bold || italic || color != 0 {
                    styles.append(JournalFormat(start: span.location, length: span.length, bold: bold, italic: italic, color: color))
                }
            }
            var value = entry.wrappedValue
            value.body = body.string
            value.formatting = styles.isEmpty ? nil : styles
            entry.wrappedValue = value
        }
    }
}

struct CalixStudy: View {
    let library: CalixLibrary
    @Environment(\.locale) private var locale
    @Environment(\.vesperTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = 49
    @State private var minutes = 25

    var body: some View {
        let focus = library.data.focus
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: .now)
        let sessions = library.data.focusHistory.filter { week?.contains($0.started) == true }.sorted { $0.started > $1.started }
        VesperPage {
            if let focus {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(focus.started)))
                    let remaining = focus.seconds.map { max(0, $0 - elapsed) } ?? elapsed
                    let progress = focus.seconds.map { 1 - Double(remaining) / Double(max(1, $0)) }
                    timerPanel(seconds: remaining, progress: progress)
                        .onChange(of: context.date, initial: true) { _, now in library.finishFocusIfNeeded(now) }
                }
            } else if library.desk.examStart != nil {
                NavigationLink { ExamDesk(library: library) } label: {
                    DeskBanner(symbol:"timer", title:"모의고사 진행 중", detail:library.desk.examTitle)
                }.buttonStyle(.plain)
            } else {
                timerPanel(seconds: minutes * 60, progress: nil)
            }
            VesperSection(title: "이번 주 집중 기록") {
                VStack(spacing: 0) {
                    LabeledContent("합계", value: studyDuration(sessions.reduce(0) { $0 + $1.seconds }))
                        .font(.subheadline.weight(.semibold))
                        .padding(16)
                    ForEach(sessions) { row in
                        Divider().padding(.horizontal, 16)
                        LabeledContent(row.started.formatted(.dateTime.month().day().hour().minute().locale(locale)),
                                       value: studyDuration(row.seconds))
                            .font(.subheadline.monospacedDigit())
                            .padding(16)
                    }
                }
                .vesperSurface()
            }
        }
        .navigationTitle("집중 타이머")
    }

    private func studyDuration(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2).locale(locale))
    }

    private func timerPanel(seconds: Int, progress: Double?) -> some View {
        VStack(spacing: 18) {
            Image(systemName: library.data.focus == nil ? "timer" : "hourglass")
                .font(.title3.weight(.medium))
                .foregroundStyle(theme.accent)
                .frame(width: 54, height: 54)
                .background(theme.accent.opacity(0.10), in: Circle())
                .overlay {
                    Circle().strokeBorder(theme.accent.opacity(0.23), lineWidth: 1)
                }
                .accessibilityHidden(true)
            Text(verbatim: seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) : String(format: "%02d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: timerSize, weight: .medium).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(countsDown: progress != nil))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: seconds)
            if let progress {
                ProgressView(value: progress)
                    .tint(theme.accent)
                    .animation(reduceMotion ? nil : .linear(duration: 0.28), value: progress)
            }
            if library.data.focus != nil {
                Button("집중 종료") { library.stopFocus() }.buttonStyle(VesperPrimaryAction())
            } else {
                Stepper("뽀모도로 \(minutes)분", value: $minutes, in: 5...120, step: 5)
                    .font(.subheadline.weight(.medium))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { startActions }
                    VStack(spacing: 8) { startActions }
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .vesperSurface(featured: true)
    }

    @ViewBuilder private var startActions: some View {
        Button("뽀모도로 시작") { library.startFocus(seconds: minutes * 60) }
            .buttonStyle(VesperPrimaryAction())
        Button { library.startFocus(seconds: nil) } label: {
            Text("자유 집중 시작")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .foregroundStyle(.primary)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(VesperPressStyle())
    }
}

private struct CalixSettings: View {
    let library: CalixLibrary
    @Environment(\.vesperTheme) private var theme
    @State private var avatar: PhotosPickerItem?
    @State private var editingProfile = false
    @State private var confirmSignOut = false
    @State private var signingOut = false
    @State private var signedOut = false
    @State private var confirmReset = false
    @State private var backupExport = false
    @State private var backupImport = false
    @State private var backupDocument: CalixBackup?
    @State private var about = false

    var body: some View {
        Form {
            Section("프로필") {
                Button { editingProfile = true } label: {
                    HStack(spacing: 16) {
                        Group {
                            if let bytes = library.data.avatar, let photo = UIImage(data: bytes) {
                                Image(uiImage: photo).resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().foregroundStyle(.tint)
                            }
                        }.frame(width: 56, height: 56).clipShape(Circle()).accessibilityHidden(true)
                        if library.data.preferences.nickname.isEmpty { Text("프로필 편집") }
                        else { Text(library.data.preferences.nickname).foregroundStyle(.primary) }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("프로필 편집"))
                PhotosPicker(selection: $avatar, matching: .images, preferredItemEncoding: .compatible) {
                    Label("사진 변경", systemImage: "photo")
                }
                if avatar != nil { ProgressView("사진 불러오는 중") }
                if library.data.avatar != nil {
                    Button("사진 지우기", role: .destructive) { library.update { $0.avatar = nil; $0.schoolPhotoDigest = "removed" } }
                        .disabled(avatar != nil)
                }
            }
            Section("화면") {
                Picker("언어", selection: optionalSetting(\.language, default: "ko")) {
                    Text("한국어").tag("ko")
                    Text("English").tag("en")
                    Text("日本語").tag("ja")
                }
                NavigationLink {
                    List(CalixTheme.allCases) { theme in
                        Button {
                            library.update { $0.preferences.theme = theme }
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 9).fill(theme.swatch).frame(width: 38, height: 28)
                                Text(LocalizedStringKey(theme.rawValue)).foregroundStyle(.primary)
                                Spacer()
                                if library.data.preferences.theme == theme {
                                    Image(systemName: "checkmark").foregroundStyle(theme.accent)
                                }
                            }
                        }
                        .accessibilityAddTraits(library.data.preferences.theme == theme ? .isSelected : [])
                    }
                    .vesperListBackground()
                    .navigationTitle("테마")
                } label: {
                    LabeledContent("테마") { Text(LocalizedStringKey(library.data.preferences.theme.rawValue)) }
                }
                NavigationLink{DialStudio(library:library)}label:{Label("홈 시계",systemImage:"clock")}
                Toggle("출결 표시", isOn: setting(\.showAttendance))
                    .tint(theme.accent)
            }
            Section("보안") {
                Toggle("앱을 나갈 때 잠금", isOn: lockSetting(\.lockOnBackground))
                    .tint(theme.accent)
                Toggle("시간표 잠금", isOn: lockSetting(\.lockTimetable))
                    .tint(theme.accent)
            }
            Section("별빛 과수원") {
                NavigationLink {AssistantChoice(library:library)}label:{Label("어시스턴트",systemImage:"person.2")}
            }
            notificationSection
            schoolSection
            Section("데이터 관리") {
                Button("일정과 학습 기록 내보내기") { exportBackup() }
                Button("Calix 백업 가져오기") { backupImport = true }
                Button("기기 데이터 초기화", role: .destructive) { confirmReset = true }
            }
            Section("앱 정보") {
                Button("Calix Vesper \(Self.version)") { about = true }
                if let url = URL(string: "https://luttechan.github.io/calix/vesper/") { Link("Calix Vesper", destination: url) }
            }
        }
        .vesperListBackground()
        .navigationTitle("설정")
        .task(id: avatar) { await applyAvatar() }
        .sheet(isPresented: $editingProfile) {
            EditForm(title: "프로필", initial: library.data.preferences, valid: {
                !$0.homeMessage.trimmed.isEmpty &&
                    CalixPreferences.validSchoolProfile(department: $0.department ?? "", studentNumber: $0.studentNumber ?? "")
            }) { item in
                TextField("닉네임", text: item.nickname)
                TextField("홈 문구", text: item.homeMessage)
                TextField("학과", text: profileText(item.department))
                TextField("학번", text: profileText(item.studentNumber)).keyboardType(.asciiCapableNumberPad)
            } save: { prefs in
                library.update {
                    $0.preferences.nickname = CalixPreferences.cleanedNickname(prefs.nickname)
                    $0.preferences.homeMessage = String(prefs.homeMessage.trimmed.prefix(120))
                    $0.preferences.department = prefs.department?.trimmed
                    $0.preferences.studentNumber = prefs.studentNumber?.trimmed
                }
            }
        }
        .fileExporter(isPresented: $backupExport, document: backupDocument, contentType: .json, defaultFilename: "Calix-iOS-Backup") { result in
            backupDocument = nil
            if case .failure = result { library.issue = "백업을 저장하지 못했습니다." }
        }
        .fileImporter(isPresented: $backupImport, allowedContentTypes: [.data]) { result in restoreBackup(result) }
        .alert("학교 계정에서 로그아웃할까요?", isPresented: $confirmSignOut) {
            Button("취소", role: .cancel) {}
            Button("로그아웃", role: .destructive, action: signOut)
        } message: { Text("이 기기에 동기화된 학교 일정과 출결이 지워집니다.") }
        .confirmationDialog("이 기기의 Calix 데이터를 초기화할까요?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("전체 초기화", role: .destructive) {
                if library.update({ $0 = CalixData() }) { AssistantPass.clear();CalixDisk().erasePrints();ReaderBytes.eraseCopies();Task { await CanvasBrowser.clearSession() }; library.refreshReminders() }
            }
        }
        .alert("Calix Vesper \(Self.version)", isPresented: $about) { Button("닫기", role: .cancel) {} }
        message: { Text("Lutein Studio") }
    }

    @ViewBuilder private var notificationSection: some View {
        Section("위젯") {
            Toggle("오늘의 학습 요약",isOn:optionalSetting(\.widgetSummary, default:false)).disabled(library.data.preferences.lockOnBackground)
            if library.data.preferences.lockOnBackground { Text("앱 잠금 중에는 위젯 내용이 숨겨집니다.").font(.footnote).foregroundStyle(.secondary) }
        }
        Section("알림") {
            Toggle("복약 알림",isOn:Binding(get:{library.data.preferences.medicationAlerts==true},set:{on in Task{await library.setMedicineAlerts(on)}}))
            Toggle("계획 시작 및 시험 종료",isOn:Binding(get:{library.data.preferences.studyAlerts == true},set:{on in Task {await library.setStudyAlerts(on)}}))
            Toggle("마감 알림", isOn: Binding(get: { library.data.preferences.notify }, set: { enabled in Task { await library.setReminders(enabled) } }))
                .tint(theme.accent)
            if library.data.preferences.notify {
                Toggle("일반 마감", isOn: optionalSetting(\.standardReminders, default: true))
                    .tint(theme.accent)
                if library.data.preferences.standardReminders != false {
                    Stepper("\(library.data.preferences.standardDays ?? 1)일 전", value: optionalSetting(\.standardDays, default: 1), in: 1...30)
                }
                Toggle("긴급 마감", isOn: optionalSetting(\.urgentReminders, default: true))
                    .tint(theme.accent)
                if library.data.preferences.urgentReminders != false {
                    Picker("긴급 알림 시점", selection: optionalSetting(\.urgentMinutes, default: 60)) {
                        ForEach(Array(Set([10, 30, 60, 120, 180, 300, library.data.preferences.urgentMinutes ?? 60])).sorted(), id: \.self) { minutes in
                            Group { if minutes % 60 == 0 { Text("\(minutes / 60)시간 전") } else { Text("\(minutes)분 전") } }.tag(minutes)
                        }
                    }
                }
                Toggle("알림 소리", isOn: setting(\.notifySound))
                    .tint(theme.accent)
            }
        }
    }

    private var schoolSection: some View {
        Section("학교 계정") {
            NavigationLink { CalixCanvas(library: library) } label: {
                Label("학교 동기화", systemImage: "arrow.triangle.2.circlepath")
            }
            Toggle("출결 동기화", isOn: optionalSetting(\.syncAttendance, default: library.data.preferences.showAttendance))
                .tint(theme.accent)
            Button { confirmSignOut = true } label: { Label("로그아웃", systemImage: "rectangle.portrait.and.arrow.right") }
            if signingOut { ProgressView("로그아웃 중") }
            if signedOut { Label("로그아웃했습니다.", systemImage: "checkmark.circle").font(.subheadline) }
        }
        .disabled(signingOut)
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0" }

    private func signOut() {
        guard !signingOut, library.update({ $0.clearSchoolAccount() }) else { return }
        signingOut = true
        signedOut = false
        Task {
            await CanvasBrowser.clearSession()
            signingOut = false
            signedOut = true
        }
    }

    private func setting<Value>(_ key: WritableKeyPath<CalixPreferences, Value>) -> Binding<Value> {
        Binding(get: { library.data.preferences[keyPath: key] }, set: { value in library.update { $0.preferences[keyPath: key] = value } })
    }

    private func optionalSetting<Value>(_ key: WritableKeyPath<CalixPreferences, Value?>, default fallback: Value) -> Binding<Value> {
        Binding(get: { library.data.preferences[keyPath: key] ?? fallback }, set: { value in
            library.update { $0.preferences[keyPath: key] = value }
        })
    }

    private func lockSetting(_ key: WritableKeyPath<CalixPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { library.data.preferences[keyPath: key] }, set: { enabled in
            Task {
                if await library.authenticate("Calix 잠금 설정을 변경합니다.") {
                    library.update { $0.preferences[keyPath: key] = enabled }
                }
            }
        })
    }

    private func profileText(_ binding: Binding<String?>) -> Binding<String> {
        Binding(get: { binding.wrappedValue ?? "" }, set: { binding.wrappedValue = $0 })
    }

    private func applyAvatar() async {
        guard let item = avatar else { return }
        defer { if avatar == item && !Task.isCancelled { avatar = nil } }
        guard let bytes = try? await item.loadTransferable(type: Data.self), !Task.isCancelled else {
            if !Task.isCancelled && avatar == item { library.issue = "사진을 읽지 못했습니다." }
            return
        }
        let photo = await Task.detached(priority: .userInitiated) { CalixAvatar.thumbnail(bytes) }.value
        guard !Task.isCancelled, avatar == item else { return }
        guard let photo else { library.issue = "사진을 읽지 못했습니다."; return }
        library.update { $0.avatar = photo }
    }

    private func exportBackup() {
        do {
            var exported = library.data
            exported.clearSchoolAccount()
            exported.journals.removeAll(where: \.secret)
            exported.grades.removeAll()
            exported.focus = nil
            exported.studyDesk = nil
            exported.studyPrints = nil
            exported.readerShelf = nil
            exported.scholarNotebook = nil
            exported.clockFace = nil
            exported.auroraLink = nil
            exported.auroraSchoolOwner = nil
            exported.auroraSchoolEvents = nil
            exported.gradeScales = nil
            exported.preferences.department = nil
            exported.preferences.studentNumber = nil
            backupDocument = try CalixBackup(contents: JSONEncoder().encode(exported))
            backupExport = true
        } catch { library.issue = "백업을 준비하지 못했습니다." }
    }

    private func restoreBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessible = url.startAccessingSecurityScopedResource()
            defer { if accessible { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size < 32 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
            let bytes = try Data(contentsOf: url)
            let windows = url.pathExtension.lowercased() == "calix"
            let imported = try windows ? DesktopBackup.read(bytes) : JSONDecoder().decode(CalixData.self, from: bytes)
            guard imported.version == 1, imported.lessons.allSatisfy({ (1...7).contains($0.weekday) && (0..<1440).contains($0.start) && (0..<1440).contains($0.end) && ($0.online || $0.start < $0.end) }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            Task {
                if windows && !imported.grades.isEmpty {
                    guard await library.authenticate("백업의 학점 정보를 가져옵니다.") else { return }
                }
                if library.update({ data in
                    for var item in imported.events where !item.remote { item.url = nil; item.feedback = nil; data.events.replace(item) }
                    for item in imported.tasks { data.tasks.replace(item) }
                    for item in imported.lessons { data.lessons.replace(item) }
                    for item in imported.journals where !item.secret { data.journals.replace(item) }
                    for item in imported.focusHistory where item.seconds > 0 { data.focusHistory.replace(item) }
                    data.holidays.merge(imported.holidays) { _, latest in latest }
                    data.offDays.merge(imported.offDays) { _, latest in latest }
                    if let offDays = imported.preferences.timetableOffDays {
                        let valid = offDays.mapValues { Array(Set($0.filter { (1...7).contains($0) })).sorted() }
                        data.preferences.timetableOffDays = (data.preferences.timetableOffDays ?? [:]).merging(valid) { _, latest in latest }
                    }
                    if windows {
                        for item in imported.grades { data.grades.replace(item) }
                        data.gradeScales = (data.gradeScales ?? [:]).merging(imported.gradeScales ?? [:]) { _, latest in latest }
                    } else {
                        data.preferences.nickname = CalixPreferences.cleanedNickname(imported.preferences.nickname)
                        data.preferences.homeMessage = imported.preferences.homeMessage
                        data.preferences.theme = imported.preferences.theme
                        if let avatar = imported.avatar, avatar.count < 1_000_000, UIImage(data: avatar) != nil { data.avatar = avatar }
                    }
                }) { library.issue = "기기 데이터에 백업을 병합했습니다." }
            }
        } catch DesktopBackup.Failure.encrypted { library.issue = "암호로 보호된 Windows 백업은 이 버전에서 열 수 없습니다." }
        catch { library.issue = "Calix 백업을 읽지 못했습니다." }
    }
}

enum CalixAvatar {
    private static let prefix = "data:image/png;base64,"

    static func digest(_ data: Data?) -> String {
        guard let data else { return "" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func decodeWire(_ wire: String) -> Data? {
        guard wire.utf8.count <= 400_000, wire.hasPrefix(prefix),
              let bytes = Data(base64Encoded: String(wire.dropFirst(prefix.count))),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, (1...256).contains(w),
              let h = props[kCGImagePropertyPixelHeight] as? Int, (1...256).contains(h),
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else { return nil }
        return bytes
    }

    static func wirePNG(_ data: Data) -> String? {
        if data.count <= 299_980 {
            let wire = prefix + data.base64EncodedString()
            if decodeWire(wire) != nil { return wire }
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 192,
              ] as CFDictionary), let bytes = UIImage(cgImage: image).pngData() else { return nil }
        let wire = prefix + bytes.base64EncodedString()
        return wire.utf8.count <= 400_000 ? wire : nil
    }

    static func thumbnail(_ data: Data) -> Data? {
        guard !data.isEmpty, data.count <= 50 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

private struct CalixBackup: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let contents: Data
    init(contents: Data) { self.contents = contents }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        contents = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: contents) }
}
