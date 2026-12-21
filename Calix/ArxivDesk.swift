import SwiftUI
import Foundation

enum ArxivIssue:String,LocalizedError {
    case query="검색어 또는 arXiv ID를 확인하세요."
    case rate="다른 검색을 처리 중입니다. 잠시 후 다시 시도하세요."
    case invalid="검색 결과를 불러올 수 없습니다."
    var errorDescription:String?{rawValue}
}
struct ArxivSearch:Hashable,Sendable {
    var query:String
    var field="all"
    var recent=false
    var offset=0
    func url() throws ->URL {
        let needle=query.trimmed
        guard !needle.isEmpty,needle.count<=220,["all","ti","au","abs","cat","id"].contains(field),(0..<1000).contains(offset) else{throw ArxivIssue.query}
        let code=needle.replacingOccurrences(of:#"^(?:arxiv:\s*|https?://(?:www\.)?arxiv\.org/(?:abs|pdf)/)"#,with:"",options:[.regularExpression,.caseInsensitive]).replacingOccurrences(of:#"\.pdf$"#,with:"",options:.regularExpression)
        var q:[URLQueryItem]=[]
        if field=="id" || LabRecord.validArxiv(code) && (field=="all" || needle != code) {
            guard LabRecord.validArxiv(code),offset==0 else{throw ArxivIssue.query}
            q=[.init(name:"id_list",value:code),.init(name:"max_results",value:"1")]
        }else{
            guard !needle.contains("://"),!needle.contains("\\"),!needle.hasPrefix("/"),!needle.hasPrefix("~"),needle.rangeOfCharacter(from:.controlCharacters)==nil else{throw ArxivIssue.query}
            if field=="cat" && needle.range(of:"^[a-zA-Z][a-zA-Z0-9.-]{0,39}$",options:.regularExpression)==nil {throw ArxivIssue.query}
            let words=needle.split(whereSeparator:\.isWhitespace)
            guard !words.isEmpty,words.count<=24 else{throw ArxivIssue.query}
            let phrase:String
            if needle.hasPrefix("\""),needle.hasSuffix("\""),needle.count>2,needle.filter({$0=="\""}).count==2 {phrase=field+":"+needle}
            else {guard !needle.contains("\"") else{throw ArxivIssue.query};phrase=words.map{field+":"+String($0)}.joined(separator:" AND ")}
            q=[.init(name:"search_query",value:phrase),.init(name:"start",value:String(offset)),.init(name:"max_results",value:"10"),.init(name:"sortBy",value:recent ? "submittedDate":"relevance"),.init(name:"sortOrder",value:"descending")]
        }
        var parts=URLComponents()
        parts.scheme="https";parts.host="export.arxiv.org";parts.path="/api/query";parts.queryItems=q
        guard let url=parts.url else{throw ArxivIssue.query}
        return url
    }
}
private final class LabFeed:NSObject,XMLParserDelegate {
    var records=[LabRecord]()
    private var inside=false
    private var value="",authors=[String]()
    private var fields=[String:String]()
    func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName:String?,attributes attributeDict:[String:String]=[:]){
        if elementName=="entry" {inside=true;authors=[];fields=[:]}
        value=""
    }
    func parser(_ parser:XMLParser,foundCharacters string:String){
        if inside {value.append(string);if value.utf8.count>100000 {parser.abortParsing()}}
    }
    func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName:String?){
        guard inside else{return}
        let cleaned=value.split(whereSeparator:\.isWhitespace).joined(separator:" ")
        if elementName=="name" {authors.append(cleaned)}
        if ["title","id","summary","published","doi","journal_ref"].contains(elementName){fields[elementName]=cleaned}
        if elementName=="entry" {
            inside=false
            guard let key=fields["id"]?.components(separatedBy:"/abs/").last,LabRecord.validArxiv(key),let title=fields["title"],!title.isEmpty else{return}
            var paper=LabRecord(.paper,title:String(title.prefix(300)))
            paper.row["arxiv"] = .text(key)
            paper.row["author"] = .text(String(authors.joined(separator:", ").prefix(300)))
            paper.row["year"] = .text(String((fields["published"] ?? "").prefix(4)))
            paper.row["note"] = .text(String((fields["summary"] ?? "").prefix(12000)))
            paper.row["venue"] = .text(String((fields["journal_ref"] ?? "").prefix(180)))
            if let doi=fields["doi"],doi.count<=200 {paper.row["doi"] = .text(doi)}
            records.append(paper)
        }
    }
    static func parse(_ data:Data)throws->[LabRecord]{
        guard data.count<2_000_000,let body=String(data:data,encoding:.utf8),body.contains("<feed"),!body.contains("<!DOCTYPE"),!body.contains("<!ENTITY") else{throw ArxivIssue.invalid}
        let parser=XMLParser(data:data),feed=LabFeed()
        parser.shouldProcessNamespaces=true
        parser.shouldResolveExternalEntities=false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate=feed
        guard parser.parse(),feed.records.count<=10 else{throw ArxivIssue.invalid}
        return feed.records
    }
}
private actor LabGateway {
    static let shared=LabGateway()
    var last=Date.distantPast
    var busy=false
    var cache=[ArxivSearch:[LabRecord]]()
    func list(_ search:ArxivSearch) async throws->[LabRecord]{
        if let known=cache[search] {return known}
        let url=try search.url()
        guard !busy else{throw ArxivIssue.rate}
        busy=true
        defer{busy=false}
        let wait=3.2-Date.now.timeIntervalSince(last)
        if wait>0{try await Task.sleep(for:.seconds(min(wait,4)))}
        try Task.checkCancellation()
        var request=URLRequest(url:url,timeoutInterval:26)
        request.setValue("CalixVesper/1.0 (https://luttechan.github.io)",forHTTPHeaderField:"User-Agent")
        request.setValue("application/atom+xml",forHTTPHeaderField:"Accept")
        let session=URLSession(configuration:.ephemeral)
        defer{session.finishTasksAndInvalidate()}
        last = .now
        let (data,response)=try await session.data(for:request)
        guard let http=response as? HTTPURLResponse,response.url?.host=="export.arxiv.org" else{throw ArxivIssue.invalid}
        if http.statusCode==429 || http.statusCode==503 {throw ArxivIssue.rate}
        guard http.statusCode==200 else{throw ArxivIssue.invalid}
        let records=try LabFeed.parse(data)
        if cache.count>=24 {cache.removeAll()}
        cache[search]=records
        return records
    }
}
struct ArxivDesk:View {
    let library:CalixLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var search=ArxivSearch(query:"")
    @State private var pending:Task<Void,Never>?
    @State private var items=[LabRecord]()
    @State private var working=false
    @State private var notice=""
    @State private var draft:LabRecord?
    @State private var more:ArxivSearch?
    @State private var stamp=UUID()
    var body:some View{
        List{
            Section{
                Picker("검색 범위",selection:$search.field){
                    Text("전체").tag("all");Text("제목").tag("ti");Text("저자").tag("au");Text("초록").tag("abs");Text("주제 분류").tag("cat");Text("arXiv ID").tag("id")
                }
                TextField("검색어",text:$search.query).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search).onSubmit{load(search)}
                Toggle("최신순",isOn:$search.recent)
                if working {HStack{ProgressView();Spacer();Button("취소"){stop()}}}
                else{Button("검색"){load(search)}.disabled(search.query.trimmed.isEmpty)}
            }footer:{Text("검색어를 arXiv에 전송합니다. Results provided by arXiv.")}
            if !notice.isEmpty{Text(notice).foregroundStyle(.secondary)}
            ForEach(items){record in
                Section{
                    LabRow(item:record)
                    DisclosureGroup("초록"){Text(record.row.field("note")).font(.subheadline).textSelection(.enabled)}
                    if let url=record.arxivURL {Link("arXiv 원문",destination:url)}
                    if let existing=library.desk.researchRecords.first(where:{$0.arxivBase==record.arxivBase}) {
                        NavigationLink("연구실에서 열기"){LabDetails(library:library,id:existing.id)}
                    }else{
                        Button("연구실에 추가"){draft=record}
                    }
                }
            }
            if let more,!working{Button("다음 10편"){load(more)}}
            Link("arXiv 이용 조건",destination:URL(string:"https://info.arxiv.org/help/api/tou.html")!)
        }.navigationTitle("arXiv").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("닫기"){dismiss()}}
            .sheet(item:$draft){LabEditor(library:library,initial:$0)}
            .onDisappear{stop()}
            .onChange(of:search){_,_ in stop();more=nil;items=[];notice=""}
    }
    private func stop(){stamp=UUID();pending?.cancel();working=false}
    private func load(_ option:ArxivSearch) {
        guard !working else{return}
        if option.offset==0 {items=[];more=nil}
        working=true;notice=""
        let id=UUID();stamp=id
        pending=Task{
            do {
                let rows=try await LabGateway.shared.list(option)
                guard stamp==id,!Task.isCancelled else{return}
                var seen=Set(items.map(\.arxivBase))
                items.append(contentsOf:rows.filter{seen.insert($0.arxivBase).inserted})
                if rows.isEmpty {notice="검색 결과가 없습니다."}
                var next=option;next.offset+=10
                more=rows.count==10 && next.offset<1000 ? next:nil
            }catch{if stamp==id {notice=(error as? ArxivIssue)?.rawValue ?? "연결 상태를 확인하세요."}}
            if stamp==id{working=false}
        }
    }
}

#if DEBUG
enum LabChecks {
    enum Issue:Error{case references,conflict,unsafeQuery}
    static func fixture(_ desk:inout StudyDeskData)throws {
        let names=["간격 효과와 장기 기억","어휘 인출과 학습 주기","외국어 습득과 피드백"]
        let originals=names.enumerated().map{i,title in
            var p=LabRecord(.paper,title:title)
            p.row["author"] = .text(["김하늘","서윤","이솔"][i]);p.row["year"] = .text(String(2024+i));p.row["pinned"] = .flag(i==0);p.row["status"] = .text(i==0 ? "done":"doing")
            return p
        }
        var graph=LabManuscript()
        graph.groups[0].papers=[originals[1].id];graph.groups[1].papers=[originals[2].id]
        graph.choose(originals[0].id)
        var project=LabRecord(.project,title:originals[0].title)
        project.row["manuscript"]=try JSONDecoder().decode(DeskValue.self,from:JSONEncoder().encode(graph))
        var field=LabRecord(.note,title:"지연 회상 실험")
        field.row["type"] = .text("experiment")
        field.row["project"] = .text(project.id)
        field.row["method"] = .text("일주일 뒤 같은 과제를 다시 수행한다.")
        field.row["tags"] = .names(["회상","어휘"])
        desk.localGraduate=true
        desk.records["research"] = .list((originals+[project,field]).map{.map($0.row)})
    }
    static func test()throws{
        var desk=StudyDeskData()
        try fixture(&desk)
        var research=desk.researchRecords
        guard research.count==5,research.first?.pinned==true,var record=research.first(where:{$0.kind == .project}),var map=record.manuscript,map.groups.count==2,map.message==nil else{throw Issue.references}
        let source=map.groups[0].papers[0];map.choose(source)
        guard map.groups[0].papers.isEmpty else{throw Issue.references}
        record.row["title"] = .text("재분류")
        desk.storeResearch(record)
        research=desk.researchRecords
        guard research.count==5,research.first(where:{$0.kind == .project})?.title=="재분류" else{throw Issue.conflict}
        let xml="""
        <feed xmlns="http://www.w3.org/2005/Atom"><entry>
        <title> Korean &amp; Japanese </title><id>http://arxiv.org/abs/2301.10101v2</id>
        <published>2023-01-01</published><author><name>A.B.</name></author><summary>Abstract.</summary></entry></feed>
        """
        let papers=try LabFeed.parse(Data(xml.utf8))
        let sample=try ArxivSearch(query:"https://arxiv.org/pdf/2301.10101v2.pdf").url()
        guard papers.count==1,papers[0].arxivBase=="2301.10101",papers[0].row.field("author")=="A.B.",papers[0].title=="Korean & Japanese",
              sample.host=="export.arxiv.org",sample.query?.contains("id_list=2301.10101v2")==true,
              (try? ArxivSearch(query:"/Documents/private.pdf").url())==nil,
              (try? LabFeed.parse(Data("<!DOCTYPE a><feed/>".utf8)))==nil else{throw Issue.unsafeQuery}
    }
}
#endif
