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
        case "ocr","export","scan","shelf","epub", "interpreter", "editor", "review", "pdfindex": InterpreterDesk(library:library)
        case "assistant-choice":VesperCompanions(library:library)
        case "orchard","garden","cocoa","closet","medals","vista": CottageDesk(library:library,garden:true)
        case "cottage","loot","atelier","cottage-map","craft","forge","interior","souvenir": CottageDesk(library:library)
        case "photo": PhotoTransferDesk(library:library){_ in}
        case "privacy": TransferPrivacy()
        case "cloud": MobileCloudView(library: library)
        case "conflict": MobileConflicts(library:library)
        case "anki": RecallDeck(library:library)
        case "study","studying","rest": CalixStudy(library: library)
        case "radio": SoundDesk(library:library)
        case "settings": CalixSettings(library: library)
        case "syncing": CampusSyncPreview()
        default: workspace
        }
        #else
        workspace
        #endif
    }

    @State private var query = ""
    @State private var editing = false
    @State private var draft: [DeskLink] = []
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shortcuts: [DeskLink] {
        DeskLink.visible(library.data.preferences.shortcutIDs, attendance: library.data.preferences.showAttendance)
    }
    private var results: [(name:String, rows:[DeskLink])] {
        DeskLink.sections.compactMap { label, items in
            let subset=items.filter{($0 != .attendance || library.data.preferences.showAttendance) && $0.matches(query)}
            return subset.isEmpty ? nil : (label, subset)
        }
    }

    private var workspace: some View {
        let sections=results
        return VesperPage {
            if query.trimmed.isEmpty { quickPanel }
            ForEach(sections.indices, id:\.self) { n in
                VesperSection(title: LocalizedStringKey(sections[n].name)) {
                    VStack(spacing:0) {
                        let rows=sections[n].rows
                        ForEach(rows) { link in
                            if link != rows.first { Divider().padding(.leading,55) }
                            menuLink(link)
                        }
                    }.vesperSurface()
                }
            }
            if sections.isEmpty { ContentUnavailableView.search(text:query) }
            if library.data.preferences.lockOnBackground && query.trimmed.isEmpty {
                Button { library.locked = true } label: {
                    Label("지금 잠금",systemImage:"lock").padding(14).frame(maxWidth:.infinity)
                }.vesperSurface()
            }
        }
        .navigationTitle("더 보기")
        .navigationDestination(for: DeskLink.self) { destination($0) }
        .searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"메뉴 검색")
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement:.topBarTrailing) {
                NavigationLink(value: DeskLink.cloud) {
                    Image(systemName: "icloud")
                }.accessibilityLabel("CalixCloud")
                NavigationLink(value: DeskLink.settings) {
                    Image(systemName: "gearshape")
                }.accessibilityLabel("설정")
            }
        }
        .sheet(isPresented:$editing) { ShortcutEdit(library:library,entries:$draft) }
        #if DEBUG
        .onAppear {
            if CalixScreenshot.page=="pins" { draft=shortcuts; editing=true }
            if CalixScreenshot.page=="find" { query="사진" }
        }
        #endif
    }

    private var quickPanel: some View {
        VStack(spacing:10) {
            HStack {
                Text("바로 가기").font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("편집") { draft=shortcuts; editing=true }.font(.subheadline.weight(.medium))
                    .padding(.leading,8).frame(minHeight:36)
            }
            if !shortcuts.isEmpty {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:typeSize.isAccessibilitySize ? 1:2),spacing:9) {
                    ForEach(shortcuts) { link in
                        NavigationLink(value: link) {
                            HStack(spacing:9) {
                                Image(systemName:link.detail.symbol).imageScale(.large)
                                    .symbolRenderingMode(.hierarchical).foregroundStyle(link.tint)
                                    .frame(width:28,height:32)
                                Text(LocalizedStringKey(link.detail.name)).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary).multilineTextAlignment(.leading).minimumScaleFactor(0.92)
                                Spacer(minLength:0)
                            }
                            .padding(.horizontal,12).padding(.vertical,5)
                            .frame(maxWidth:.infinity,minHeight:64)
                            .background(link.tint.opacity(0.13),in:.rect(cornerRadius:16))
                            .overlay { RoundedRectangle(cornerRadius:16).stroke(link.tint.opacity(0.22)) }
                            .contentShape(Rectangle())
                        }.buttonStyle(VesperPressStyle())
                    }
                }
            }
        }
    }

    private func menuLink(_ item:DeskLink) -> some View {
        NavigationLink(value:item) {
            HStack(spacing:10) {
                Image(systemName:item.detail.symbol)
                    .frame(width:33,height:33)
                    .foregroundStyle(library.data.preferences.theme.accent)
                    .background(library.data.preferences.theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:9))
                Text(LocalizedStringKey(item.detail.name)).font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.padding(.horizontal,12).padding(.vertical,8).contentShape(Rectangle())
        }.buttonStyle(VesperPressStyle())
    }

    @ViewBuilder private func destination(_ item:DeskLink) -> some View {
        switch item {
        case .timetable: CalixTimetable(library:library)
        case .plans: EnrollmentAccess(library:library)
        case .checklist: CalixChecklist(library:library)
        case .grades: CalixGrades(library:library)
        case .attendance: CalixAttendanceList(library:library)
        case .canvas: CalixCanvas(library:library)
        case .planner: StudyDesk(library:library)
        case .timer: CalixStudy(library:library)
        case .music: SoundDesk(library:library)
        case .trends: StudyTrends(library:library)
        case .exam: ExamDesk(library:library)
        case .recall: RecallDeck(library:library)
        case .lab: PaperDesk(library:library)
        case .reader: InterpreterDesk(library:library)
        case .scholar: AcademicDesk(library:library,mode:.scholar)
        case .orchard: CottageDesk(library:library,garden:true)
        case .cottage: CottageDesk(library:library)
        case .card: RecordStudio(library:library)
        case .journal: CalixDiary(library:library,secret:false)
        case .secret: CalixDiary(library:library,secret:true)
        case .cloud: MobileCloudView(library:library)
        case .aurora: AuroraLinkView(library:library)
        case .settings: CalixSettings(library:library)
        }
    }
}

// Keep stable menu IDs in each device's encrypted preferences.
private enum DeskLink: String, CaseIterable, Identifiable, Hashable {
    case timetable, plans, checklist, grades, attendance, canvas, planner, timer, music, trends, exam, recall, lab, reader, scholar, orchard, cottage, card, journal, secret, cloud, aurora, settings
    var id: String { rawValue }
    var detail: (name: String, symbol: String, terms: String) {
        switch self {
        case .timetable: ("시간표", "rectangle.split.3x3", "Timetable 時間割 academic timetable 강의 교시 학기")
        case .plans: ("수강신청 계획표", "rectangle.grid.3x2", "Course planning 履修計画 BUFS 부산외대 졸업 사정 연도")
        case .checklist: ("체크리스트", "checklist", "Checklist チェックリスト 할 일 오늘 해야 할 일 todo 과제 복습")
        case .grades: ("학점 계산기", "graduationcap", "GPA calculator 成績計算 성적 이수 GPA 평점 학기")
        case .attendance: ("출결", "checkmark.seal", "Attendance 出欠 출석 지각 결석")
        case .canvas: ("학교 동기화", "arrow.triangle.2.circlepath", "Campus sync 大学との同期 학교 계정 canvas 이클래스 LearningX")
        case .planner: ("플래너", "book.pages", "Planner プランナー 계획 메모 오늘의 한 줄 한줄 독서 책 식사 식단 영양 칼로리 혈당 혈압 수면 약 복약 건강 사진 달력 공부 목표 습관")
        case .timer: ("집중 타이머", "timer", "Focus timer 集中タイマー 휴식 뽀모도로 타이머 기록 Pomodoro 공부 스톱워치")
        case .music: ("집중 음악", "waveform", "Focus audio 集中サウンド 비 소리 백색소음 음악 재생 음원")
        case .trends: ("학습 통계", "chart.bar.xaxis", "Study stats 学習統計 학습량 집중량 그래프")
        case .exam: ("실전 모의고사", "timer.square", "Mock exams 模擬試験 시험 수능 가채점 OMR TOEIC TOEFL IELTS HSK JLPT")
        case .recall: ("Anki", "rectangle.stack.badge.play", "Anki 덱 안키 단어장 암기 복습")
        case .lab: ("연구실", "books.vertical", "Research library 研究室 논문 문헌 arxiv DOI 연구 노트 연구실 파일 PDF")
        case .reader: ("Calix Interpreter", "doc.richtext", "Calix Interpreter pdf 편집 뷰어 편집기 편집 병합 인쇄 열람 통번역 번역 주석 OCR 단어장 EPUB DOCX 스캔 서재")
        case .scholar: ("Calix Scholar", "function", "Calix Scholar 계산기 함수 그래프 물리 화학 언어학 통사 분석 수학 공학 통계")
        case .orchard: ("별빛 과수원", "leaf", "Starlight Orchard 星明かりの果樹園 과수원 호감도 과일 호감도 캐릭터 키우기 칭호 배지 가나 클로네")
        case .cottage: ("소꿉집", "house", "Cottage 小さなお家 달빛 상자 별의 항로 합성 가구 인테리어 지도 아이템 별빛 강화")
        case .card: ("기록 카드", "square.on.square", "Study cards 記録カード 스토리 사진 공유 인스타")
        case .journal: ("일기장", "book.closed", "Diary 日記帳 하루 일기")
        case .secret: ("비밀 일기", "lock.doc", "Private diary 秘密の日記 잠금 비밀일기")
        case .cloud: ("CalixCloud", "icloud", "CalixCloud 동기화 사진 전송 받기 기기 연동 계정 클라우드 캘릭스클라우드 사진 보내기 휴대폰")
        case .aurora: ("Aurora 연동", "laptopcomputer.and.iphone", "Connect to Aurora Auroraと連携 컴퓨터 PC 와이파이 직접 QR 기기 연결")
        case .settings: ("설정", "gearshape", "Settings 設定 어시스턴트 잠금 설정 시계 테마 위젯 알림 보안 프로필 가나 클로네 개인정보처리방침 개인정보 보호 Privacy プライバシー")
        }
    }

    static let sections: [(String, [DeskLink])] = [
        ("학습", [.timetable, .plans, .checklist, .grades, .attendance, .canvas]),
        ("학습 도구", [.planner, .timer, .music, .trends, .exam, .recall]),
        ("연구", [.lab, .reader, .scholar]),
        ("별빛 과수원", [.orchard, .cottage]),
        ("기록", [.card, .journal, .secret]),
        ("Calix", [.cloud, .aurora, .settings]),
    ]
    static let standard: [DeskLink] = [.planner, .timer, .reader, .orchard]

    static func visible(_ saved: [String]?, attendance: Bool) -> [DeskLink] {
        guard let saved else { return standard }
        var rows = [DeskLink]()
        for key in saved {
            guard let item = DeskLink(rawValue: key), !rows.contains(item), attendance || item != .attendance else { continue }
            rows.append(item)
            if rows.count == 4 { break }
        }
        return rows
    }

    func matches(_ query: String) -> Bool {
        let key = query.filter { !$0.isWhitespace }
        return key.isEmpty || (detail.name + " " + detail.terms).filter { !$0.isWhitespace }.localizedCaseInsensitiveContains(key)
    }
    var tint: Color {
        switch self {
        case .lab, .reader, .scholar, .cloud: .teal
        case .planner, .card, .cottage, .journal: .orange
        case .orchard, .canvas, .grades: .green
        case .music, .recall, .aurora: .blue
        default: .purple
        }
    }
}

private struct ShortcutEdit: View {
    let library: CalixLibrary
    @Binding var entries: [DeskLink]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(entries) { item in
                        Label(LocalizedStringKey(item.detail.name), systemImage: item.detail.symbol)
                    }
                    .onMove { entries.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { entries.remove(atOffsets: $0) }
                } header: {
                    HStack {
                        Text("바로 가기")
                        Spacer()
                        Text("\(entries.count) / 4").monospacedDigit()
                    }
                }
                Section {
                    ForEach(DeskLink.allCases.filter { !entries.contains($0) && ($0 != .attendance || library.data.preferences.showAttendance) }) { item in
                        Button { entries.append(item) } label: {
                            HStack {
                                Image(systemName:"plus.circle.fill").foregroundStyle(entries.count < 4 ? Color.green : .secondary)
                                Text(LocalizedStringKey(item.detail.name)).foregroundStyle(.primary)
                                Spacer()
                            }.frame(minHeight:30).contentShape(Rectangle())
                        }.disabled(entries.count >= 4)
                    }
                } header: { Text("모든 메뉴") }
                Button("기본 구성으로 재설정") { entries = DeskLink.standard }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("바로 가기 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        let value = entries.map(\.rawValue)
                        if library.update({ $0.preferences.shortcutIDs = value }) { dismiss() }
                    }
                }
            }
        }
    }
}

#if DEBUG
enum MenuChecks {
    private enum Failure: Error { case order, routing, filter }
    static func test() throws {
        let all=DeskLink.sections.flatMap{$0.1}
        guard Set(all)==Set(DeskLink.allCases),Set(all).count==all.count else{throw Failure.routing}
        let custom=["attendance","reader","reader","retired","lab","planner","timer","cloud"]
        guard DeskLink.visible(custom, attendance:false)==[.reader,.lab,.planner,.timer],
              DeskLink.visible(nil,attendance:false)==DeskLink.standard,
              DeskLink.visible([],attendance:true).isEmpty else{throw Failure.order}
        guard DeskLink.cloud.matches("사진 전송"), DeskLink.reader.matches("PDF 편집"),
              DeskLink.lab.matches("arXiv"),DeskLink.cottage.matches("가구"),
              DeskLink.timer.matches("Pomodoro"),DeskLink.orchard.matches("果樹園") else{throw Failure.filter}
    }
}
#endif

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
                NavigationLink {VesperCompanions(library:library)}label:{Label("어시스턴트",systemImage:"person.2")}
            }
            notificationSection
            schoolSection
            Section("데이터 관리") {
                Button("일정과 학습 기록 내보내기") { exportBackup() }
                Button("Calix 백업 가져오기") { backupImport = true }
                Button("기기 데이터 초기화", role: .destructive) { confirmReset = true }
            }
            Section("앱 정보") {
                NavigationLink { TransferPrivacy() } label: {
                    Label("데이터와 개인정보", systemImage: "hand.raised")
                }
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
                let tracks=library.desk.soundFiles ?? []
                if library.update({ $0 = CalixData() }) {
                    StudyAudio.shared.stop()
                    tracks.forEach{$0.removeCopy()}
                    MobileVault.clear();AssistantPass.clear();CalixDisk().erasePrints();ReaderBytes.eraseCopies();Task { await CanvasBrowser.clearSession() }; library.refreshReminders() }
            }
        } message: {
            Text("이 iPhone의 기록과 첨부 파일을 삭제합니다. 전송하거나 백업하지 않은 자료는 복구할 수 없습니다.")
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
