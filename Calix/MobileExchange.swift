import CryptoKit
import SwiftUI
import Foundation

// Keep the type of an integer, boolean or missing value on a Python round trip.
enum DeskValue: Codable, Hashable {
    case null, text(String), whole(Int), real(Double), flag(Bool), list([DeskValue]), map([String: DeskValue])
    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if box.decodeNil() { self = .null }
        else if let v = try? box.decode(Bool.self) { self = .flag(v) }
        else if let v = try? box.decode(Int.self) { self = .whole(v) }
        else if let v = try? box.decode(Double.self) { self = .real(v) }
        else if let v = try? box.decode(String.self) { self = .text(v) }
        else if let v = try? box.decode([DeskValue].self) { self = .list(v) }
        else { self = .map(try box.decode([String: DeskValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .text(let v): try c.encode(v)
        case .whole(let v): try c.encode(v)
        case .real(let v): try c.encode(v)
        case .flag(let v): try c.encode(v)
        case .list(let v): try c.encode(v)
        case .map(let v): try c.encode(v)
        }
    }
    var object: [String:DeskValue] { if case .map(let v) = self { return v }; return [:] }
    var array: [DeskValue] { if case .list(let v) = self { return v }; return [] }
    var string: String {
        switch self {
        case .text(let v): return v
        case .whole(let v): return String(v)
        case .real(let v): return String(v)
        case .flag(let v): return v ? "예" : "아니요"
        default: return ""
        }
    }
    subscript(key: String) -> DeskValue { object[key] ?? .null }
}
typealias DeskRow = [String:DeskValue]
extension Dictionary where Key == String, Value == DeskValue {
    func field(_ name: String) -> String { self[name]?.string ?? "" }
    func number(_ name: String) -> Int { Int(field(name)) ?? 0 }
    func yes(_ name: String) -> Bool { self[name] == .flag(true) }
}
struct DeskEdit: Codable, Equatable {
    var kind, id: String
    var base: String?
    var value: DeskRow?
}
struct StudyDeskData: Codable {
    var owner: String?
    var revision = 0
    var records: DeskRow = [:]
    var versions: [String:String] = [:]
    var edits: [String:DeskEdit] = [:]
    var sent: [String:DeskEdit] = [:]
    var conflicts: [String:DeskEdit] = [:]
    var health = false
    var syncedAt: Date?
    var exams: [DeskRow] = []
    var papers: [DeskRow] = []
    var localGraduate:Bool?
    var focusChoices:FocusLabel?
    var soundFiles:[StudyTrack]?
    var favoriteFruit:Int?
    var companionID:String?
    var connectedRoom:Cottage?
    var localRoom:Cottage?
    var examRun:ExamRun?
    var examStart: Date?
    var examDuration = 0
    var examTitle = ""
    func items(_ kind: String) -> [DeskRow] {
        let updates=edits.values.filter{$0.kind==kind}
        let touched=Set(updates.map(\.id))
        let list=(records["planner"]?[kind].array.compactMap { item->DeskRow? in
            touched.contains(item["id"].string) ? nil:item.object
        } ?? []) + updates.compactMap(\.value)
        return list.sorted { $0.field("id") > $1.field("id") }
    }
    mutating func save(_ kind: String, _ row: DeskRow, delete: Bool = false) {
        let id = row.field("id"), key = kind + "/" + id
        if delete && versions[key] == nil && sent[key] == nil { edits[key] = nil; return }
        edits[key] = DeskEdit(kind: kind, id: id, base: versions[key], value: delete ? nil : row)
    }
    mutating func receive(_ incoming: MobileSnapshot, account: String, revision next: Int) {
        let refused = Set(incoming.snapshot.conflicts)
        for (key, edit) in sent {
            if refused.contains("planner/" + key) {
                conflicts[key] = edits[key] ?? edit
                edits[key] = nil
                continue
            }
            if edits[key] == edit { edits[key] = nil }
            else if edits[key] != nil { edits[key]?.base = incoming.versions[key] }
        }
        sent.removeAll()
        receiveCottage(incoming.extra)
        records = incoming.extra
        health = incoming.health
        versions = incoming.versions
        owner = account
        revision = next
        syncedAt = Date()
    }
}
struct MobileSnapshot: Decodable {
    let workspace: String
    let snapshot: AuroraSnapshot
    let extra: DeskRow
    let versions: [String:String]
    let health: Bool
}
private struct MobileReply: Encodable {
    let workspace: String
    let offer: AuroraOffer
    let edits: [DeskEdit]
}
private struct MobileEnvelope: Decodable {
    let revision: Int
    let side, body: String?
}
private struct MobileLogin: Decodable {
    struct User: Decodable { let id: String }
    let user: User
    let access_token: String
}
enum ExchangeIssue: String, Error {
    case login = "이메일과 비밀번호를 확인하세요."
    case pending = "iPhone 변경 사항이 전송됐습니다. Aurora에서 Vesper 동기화를 실행하세요."
    case first = "Aurora에서 Vesper 동기화를 먼저 실행하세요."
    case mismatch = "연동 계정 또는 PC가 다릅니다."
    case key = "Aurora의 iPhone 연결 키를 확인하세요."
    case outdated = "다른 기기에서 변경했습니다. 다시 동기화하세요."
    case network = "서버에 연결하지 못했습니다."
    case setup = "Vesper 서버 설정을 확인하세요."
    case large = "첨부 파일을 제외한 자료가 16MiB를 넘습니다."
}
private final class CloudRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
struct MobileExchange {
    static let project = "https://suoshfcspxexucqmgctj.supabase.co"
    static let publicKey = "sb_publishable_KONrGHFZR-gxwvT3FXqr2Q_hjZlgYge"
    let session: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 70
        session = URLSession(configuration: config, delegate: CloudRedirect(), delegateQueue: nil)
    }
    private func request<T:Decodable>(_ path: String, _ fields: [String:Any], bearer: String? = nil) async throws -> T {
        guard let url = URL(string: Self.project + path) else { throw ExchangeIssue.setup }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = try JSONSerialization.data(withJSONObject: fields, options: .withoutEscapingSlashes)
        req.setValue(Self.publicKey, forHTTPHeaderField:"apikey")
        req.setValue("application/json", forHTTPHeaderField:"Content-Type")
        if let bearer { req.setValue("Bearer " + bearer, forHTTPHeaderField:"Authorization") }
        let (bytes, response) = try await session.data(for:req)
        guard let http = response as? HTTPURLResponse else { throw ExchangeIssue.network }
        switch http.statusCode {
        case 200: break
        case 409: throw ExchangeIssue.outdated
        case 413: throw ExchangeIssue.large
        case 404: throw ExchangeIssue.setup
        case 400,401,403: throw ExchangeIssue.login
        default: throw ExchangeIssue.network
        }
        guard bytes.count < 24 * 1024 * 1024 else { throw ExchangeIssue.large }
        return try JSONDecoder().decode(T.self, from: bytes)
    }
    static func key(_ code: String) throws -> SymmetricKey {
        let urlSafe = code.replacingOccurrences(of:"-", with:"+").replacingOccurrences(of:"_", with:"/")
        guard code.utf8.count == 43, let bytes = Data(base64Encoded:urlSafe + "="), bytes.count == 32 else { throw ExchangeIssue.key }
        return SymmetricKey(data:bytes)
    }
    static func aad(_ owner:String, _ side:String, _ revision:Int) -> Data {
        Data("calix-mobile-v1|\(project)|\(owner)|\(side)|\(revision)".utf8)
    }
    static func open(_ text:String, key:SymmetricKey, owner:String, revision:Int) throws -> MobileSnapshot {
        guard let raw = Data(base64Encoded:text), raw.count <= 16*1024*1024+28,
              let box = try? AES.GCM.SealedBox(combined:raw),
              let value = try? AES.GCM.open(box,using:key,authenticating:aad(owner,"aurora",revision)) else { throw ExchangeIssue.key }
        return try JSONDecoder().decode(MobileSnapshot.self,from:value)
    }
    func fetch(_ email:String, password:String, key:SymmetricKey, bound:String?) async throws -> (MobileSnapshot,Int,String,String) {
        let auth:MobileLogin = try await request("/auth/v1/token?grant_type=password",["email":email,"password":password])
        let uid = auth.user.id.lowercased()
        if let bound, uid != bound { throw ExchangeIssue.mismatch }
        let mail:MobileEnvelope = try await request("/rest/v1/rpc/calix_mobile_read",[:],bearer:auth.access_token)
        guard mail.revision > 0, let body = mail.body else { throw ExchangeIssue.first }
        guard mail.side == "aurora" else { throw ExchangeIssue.pending }
        return (try Self.open(body,key:key,owner:uid,revision:mail.revision), mail.revision, uid, auth.access_token)
    }
    func post(_ offer:AuroraOffer, edits:[DeskEdit], workspace:String, key:SymmetricKey, owner:String, token:String, revision:Int) async throws {
        let message = MobileReply(workspace:workspace,offer:offer,edits:edits)
        let payload = try JSONEncoder().encode(message)
        guard payload.count <= 16*1024*1024 else { throw ExchangeIssue.large }
        let box = try AES.GCM.seal(payload,using:key,authenticating:Self.aad(owner,"vesper",revision+1))
        guard let body = box.combined else { throw ExchangeIssue.key }
        let stored:Int = try await request("/rest/v1/rpc/calix_mobile_write",
                    ["p_expected":revision,"p_side":"vesper","p_body":body.base64EncodedString()],bearer:token)
        guard stored == revision+1 else { throw ExchangeIssue.outdated }
    }
}

struct MobileCloudView: View {
    let library: CalixLibrary
    @Environment(\.scenePhase) private var phase
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var result = ""
    @State private var issue = ""
    @State private var job: Task<Void,Never>?
    @State private var scan = false
    @State private var confirmed = false
    private var last: StudyDeskData { library.data.studyDesk ?? StudyDeskData() }
    var body: some View {
        Form {
            Section {
                Label("Calix Account",systemImage:"icloud").font(.headline)
                if let date = last.syncedAt {
                    LabeledContent("마지막 수신") { Text(date.formatted(date:.abbreviated,time:.shortened)) }
                }
                TextField("이메일",text:$email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    .autocorrectionDisabled().textContentType(.username)
                SecureField("비밀번호",text:$password).textContentType(.password)
                HStack {
                    SecureField("iPhone 연결 키",text:$code)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button { scan = true } label:{ Image(systemName:"qrcode.viewfinder") }.accessibilityLabel("연결 키 스캔")
                }
            } footer: { Text("Aurora 설정 → 기기 동기화 → Vesper 동기화") }
            .disabled(job != nil)
            Section {
                if job != nil {
                    HStack { ProgressView(); Text("동기화 중"); Spacer(); Button("취소",role:.cancel) { job?.cancel() } }
                } else {
                    Button { confirmed = true } label: { Label("동기화",systemImage:"arrow.triangle.2.circlepath") }
                        .disabled(email.trimmed.isEmpty || password.isEmpty || code.trimmed.count != 43)
                }
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                if !result.isEmpty { Text(result) }
                if last.conflicts.count > 0 { Text("플래너 검토 \(last.conflicts.count)건") }
            } footer: { Text("사진, 첨부 파일, 비밀 일기 제외. 건강 기록은 Aurora에서 별도 동의한 경우에만 연동됩니다.") }
        }
        .studySurface().navigationTitle("CalixCloud")
        .confirmationDialog("학점, 일반 일기, 일정, 학습 및 플래너 변경 사항을 이 계정으로 전송합니다.",isPresented:$confirmed,titleVisibility:.visible) {
            Button("동기화",action:sync)
            Button("취소",role:.cancel) {}
        }
        .sheet(isPresented:$scan) {
            NavigationStack {
                AuroraScanner { raw in
                    scan = false
                    if let raw, raw.hasPrefix("calix-mobile:") { code = String(raw.dropFirst(13)) }
                    else { issue = ExchangeIssue.key.rawValue }
                }.toolbar { Button("닫기"){ scan = false } }
            }
        }
        .onDisappear { clear() }
        .onChange(of:phase) { _, p in if p == .background { clear() } }
    }
    private func clear() { job?.cancel(); password = ""; code = "" }
    private func sync() {
        guard job == nil, !library.locked, !library.unavailable else { return }
        issue = ""; result = ""
        job = Task { @MainActor in
            defer { job = nil; password = ""; code = "" }
            let service = MobileExchange()
            defer { service.session.invalidateAndCancel() }
            do {
                guard await library.authenticate("학점과 개인 기록 동기화") else { return }
                let key = try MobileExchange.key(code.trimmed)
                let (packet,revision,uid,token) = try await service.fetch(email.trimmed,password:password,key:key,bound:last.owner)
                try Task.checkCancellation()
                guard !library.locked, !library.unavailable else { return }
                var link = library.data.auroraLink ?? AuroraLinkState(workspace:packet.workspace)
                guard link.workspace == packet.workspace, last.revision <= revision,
                      last.owner == nil || last.owner == uid else { throw ExchangeIssue.mismatch }
                var desk = library.desk
                guard desk.revision==last.revision,desk.owner==last.owner else { throw ExchangeIssue.mismatch }
                if revision > desk.revision {
                    let before = library.data
                    desk.receive(packet,account:uid,revision:revision)
                    guard library.update({ data in
                        AuroraWorkspace.apply(packet.snapshot,baseline:AuroraWorkspace.collect(before,link),
                            baselineSchool:AuroraWorkspace.schoolRows(before),cloud:true,data:&data,link:&link)
                        data.auroraLink = link
                        data.studyDesk = desk
                    }) else { throw AuroraLinkError.save }
                }
                var outgoing = AuroraWorkspace.offer(library.data,link,receipt:UUID().uuidString,name:"Vesper",includeMedia:false)
                if packet.snapshot.readerVersion==1,packet.snapshot.readerSkipped==false,let shelf=library.data.readerShelf,shelf.share {
                    outgoing.readerVersion=1
                    outgoing.readerProgress=shelf.portableProgress
                }
                let pending = desk.edits.filter { _, edit in desk.health || !["day","habit","medicine"].contains(edit.kind) }
                try Task.checkCancellation()
                try await service.post(outgoing,edits:Array(pending.values),workspace:link.workspace,key:key,owner:uid,token:token,revision:revision)
                guard library.update({ data in data.studyDesk?.sent = pending }) else { throw AuroraLinkError.save }
                result = "기록 수신 및 전송 완료. Aurora에서 Vesper 동기화를 실행하세요."
                if link.conflicts > 0 { result += " 양쪽 수정 \(link.conflicts)건" }
            } catch let error as ExchangeIssue { issue = error.rawValue }
            catch is CancellationError { issue = "동기화 취소" }
            catch AuroraLinkError.save { issue = "기기에 저장하지 못했습니다." }
            catch { issue = "동기화를 완료하지 못했습니다. 연결과 앱 버전을 확인하세요." }
        }
    }
}

#if DEBUG
extension MobileExchange {
    @MainActor static func testFixture() throws {
        // Synthetic Aurora fixture. No network or account required.
        let owner = "11111111-1111-1111-1111-111111111111"
        let secret = try key("AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8")
        let incoming = try open("AE08AZMLd98x1IeJb2/S/83AQImiqXc9+p6j9vLa6HpFXCtjZQh1KE1lQ1pIzX3f+LK7z/qtoBctW+Z5+OtWrXBM7U1SNZsaThwNSBRtP2P2taXis43eCHkOVHIKoY7l1Lq8bVV8Uypst5foKH921D22i/tuFpb8CnRPesKe2731sya6rkkZaJ9lJKJGLdx6NRMsLOhOvGtPJwaYb32i9YOwGkmUJg7gEEkaj+m22KC9bBxmIv3xgxvX+wcxE6QcxGkkuKjcquRxvuoOv1U4Feo3YoVDdk5kfr2eanZ7DdfEDnezvt6nQjP3U9ausSWXe2lgtWsXIXt8Ra3e2dEbk+UBpRU=",key:secret,owner:owner,revision:1)
        var desk = StudyDeskData()
        desk.receive(incoming,account:owner,revision:1)
        guard var row = desk.items("memo").first,row.field("text") == "연습" else {throw ExchangeIssue.key}
        row["text"] = .text("회신")
        desk.save("memo",row)
        let offer = AuroraWorkspace.offer(CalixData(),AuroraLinkState(workspace:incoming.workspace),receipt:"sample",name:"Vesper",includeMedia:false)
        let reply = MobileReply(workspace:incoming.workspace,offer:offer,edits:Array(desk.edits.values))
        let encrypted = try AES.GCM.seal(JSONEncoder().encode(reply),using:secret,authenticating:aad(owner,"vesper",2))
        guard let body = encrypted.combined else {throw ExchangeIssue.key}
        try body.base64EncodedString().write(to:URL.documentsDirectory.appendingPathComponent("test-reply.txt"),atomically:true,encoding:.utf8)
    }
}
#endif
