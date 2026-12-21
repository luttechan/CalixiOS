import SwiftUI
import PDFKit
import NaturalLanguage
import Vision

struct Evidence:Identifiable {
    let id=UUID()
    let page:Int
    let sentence:String
    let term:String
}
enum ReadingLab {
    static func newLines(_ source:String,comparedTo: String)->String{
        func fold(_ line:String)->String{
            line.folding(options:[.caseInsensitive,.widthInsensitive],locale:Locale(identifier:"ko_KR"))
                .filter{!$0.isWhitespace}
        }
        let known=fold(String(comparedTo.prefix(500_000)))
        var seen=Set(comparedTo.prefix(500_000).split(whereSeparator:\.isNewline).map{fold(String($0))})
        return source.prefix(80_000).split(whereSeparator:\.isNewline).prefix(2000).compactMap{part->String? in
            let row=String(part).trimmed,token=fold(row)
            guard !token.isEmpty,seen.insert(token).inserted else{return nil}
            if token.count>=6 && known.contains(token){return nil}
            return row
        }.joined(separator:"\n")
    }

    static func extracts(_ rows:[(Int,String)]) -> [Evidence] {
        let tokenizer=NLTokenizer(unit:.sentence)
        var all=[(Int,String,[String])]()
        var frequency=[String:Int]()
        for (p,text) in rows {
            if Task.isCancelled || all.count>=4000 {break}
            tokenizer.string=text
            tokenizer.enumerateTokens(in:text.startIndex..<text.endIndex) { r,_ in
                let sentence=String(text[r].prefix(450)).trimmed
                let tokens=sentence.split(whereSeparator:{!$0.isLetter}).map(String.init).filter {
                    $0.count>1 && !["that","this","with","from","the","are","can","for","and","was","were","have","있다","없는","한다","있는","대한","이런","통해","이를"].contains($0.lowercased())
                }
                if sentence.count>=12 && !tokens.isEmpty {
                    all.append((p,sentence,tokens))
                    for word in Set(tokens) {frequency[word.lowercased(),default:0]+=1}
                }
                return all.count<4000 && !Task.isCancelled
            }
        }
        var result=[(Double,Evidence)]()
        for (page,sentence,tokens) in all {
            let score=tokens.reduce(0.0){$0+log(Double(1+(frequency[$1.lowercased()] ?? 0)))}/sqrt(Double(tokens.count))
            let term=tokens.max{ (frequency[$0.lowercased()] ?? 0)<(frequency[$1.lowercased()] ?? 0)} ?? ""
            result.append((score,Evidence(page:page,sentence:sentence,term:term)))
        }
        return result.sorted{$0.0>$1.0}.prefix(12).map{$0.1}.sorted{$0.page<$1.page}
    }
    static func recognize(_ image:CGImage, langs:[String]) throws ->String {
        let request=VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection=true
        let supported=try request.supportedRecognitionLanguages()
        let chosen=langs.filter{ supported.contains($0) }
        guard !chosen.isEmpty else {throw StudioIssue.invalid}
        request.recognitionLanguages=chosen
        try VNImageRequestHandler(cgImage:image).perform([request])
        return request.results?.compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n") ?? ""
    }
    static func bracket(_ sentence:String)->String {
        let tokens=sentence.split(whereSeparator:{$0.isWhitespace}).prefix(128).map(String.init)
        guard !tokens.isEmpty else {return ""}
        let tagger=NLTagger(tagSchemes:[.lexicalClass])
        tagger.string=sentence
        var verb:String?
        tagger.enumerateTags(in:sentence.startIndex..<sentence.endIndex,unit:.word,scheme:.lexicalClass,options:[.omitPunctuation,.omitWhitespace]) { tag,r in
            if tag == .verb {verb=String(sentence[r]);return false}
            return true
        }
        let split=tokens.firstIndex(where:{$0==verb}) ?? max(0,tokens.count-1)
        return "(S (NP "+tokens.prefix(split).joined(separator:" ")+") (VP "+tokens.dropFirst(split).joined(separator:" ")+"))"
    }
}
struct StudioStudy:View {
    @Bindable var session:ReaderSession
    let mode:ReaderSession.Panel
    @State private var term=""
    @State private var meaning=""
    @State private var sample=""
    @State private var phrase=""
    @State private var lang="auto"
    @State private var range=""
    @State private var position=0
    @State private var current=0
    @State private var worker:Task<Void,Never>?
    @State private var status=""
    @State private var file:StudioOutput?
    @State private var send=false
    @State private var translate=false
    @State private var extracts=[Evidence]()
    @State private var revealed=Set<UUID>()
    @State private var quiz=false
    @State private var confirm=false
    @State private var outputImage:UIImage?
    @State private var imageCrop=false
    @State private var cropped:Data?
    @State private var loseDraft=false
    @State private var selectedOnly=false
    @State private var viewport=CGRect(x:0,y:0,width:1,height:1)
    private var cards:[ReaderCard] {session.book.cards}
    private var matched:ReaderCard? {cards.first{$0.term.localizedCaseInsensitiveCompare(term.trimmed) == .orderedSame}}
    private var recognized:[Int] {session.book.recognized.keys.sorted()}
    private func export(_ item:StudioOutput){file=item;send=true}
    private func saveCard() {
        guard cards.count<5000 else {status="단어장 한도에 도달했습니다.";return}
        if let match=matched,let n=cards.firstIndex(where:{$0.id==match.id}) {
            if !sample.trimmed.isEmpty && !match.example.contains(sample.trimmed) {
                session.book.cards[n].example += "\n\(session.book.page+1)쪽  "+String(sample.trimmed.prefix(2000))
            }
            if !meaning.trimmed.isEmpty {session.book.cards[n].definition=String(meaning.trimmed.prefix(1000))}
            session.book.cards[n].reviewed=false
        } else {
            session.book.cards.append(ReaderCard(term:String(term.trimmed.prefix(200)),definition:String(meaning.trimmed.prefix(1000)),page:session.book.page,example:String(sample.prefix(2000))))
        }
        session.persist()
        term="";meaning="";sample=""
    }
    @ViewBuilder private var cardSections:some View {
        if session.copyable {
            Section("새 단어") {
                TextField("단어",text:$term)
                TextField("뜻",text:$meaning,axis:.vertical)
                TextField("예문",text:$sample,axis:.vertical).lineLimit(2...5)
                Button(matched==nil ? "단어 저장":"기존 단어에 예문 추가",action:saveCard)
                    .disabled(term.trimmed.isEmpty || (matched==nil && meaning.trimmed.isEmpty))
            }
        }
        Section("복습  \(cards.filter(\.reviewed).count) / \(cards.count)") {
            ForEach(cards){card in
                DisclosureGroup(card.term) {
                    Text(card.definition).font(.headline)
                    Text(card.example).textSelection(.enabled)
                    NavigationLink{
                        AnkiNote(library:session.library,card:card,title:session.book.title)
                    }label:{Label("AnkiMobile로 보내기",systemImage:"rectangle.stack.badge.plus")}
                    HStack {
                        Button("\(card.page+1)쪽"){session.jump(card.page,to:card.term)}
                        Spacer()
                        Button(card.reviewed ? "다시 학습":"복습 완료") {
                            if let i=cards.firstIndex(where:{$0.id==card.id}) {session.book.cards[i].reviewed.toggle();session.persist()}
                        }
                    }.buttonStyle(.borderless)
                }.swipeActions {Button("삭제",role:.destructive){session.book.cards.removeAll{$0.id==card.id};session.persist()}}
            }
        }
        if !cards.isEmpty {
            Button("Anki용 TSV 저장",systemImage:"square.and.arrow.up") {
                let rows=cards.map{$0.tsv(title:session.book.title)}.joined(separator:"\n")
                export(StudioOutput(Data(("#separator:tab\n#html:true\n"+rows).utf8),"Calix Cards.tsv",.tabSeparatedText))
            }
        }
    }
    private var dirtyOCR:Bool{
        mode == .ocr && (session.book.recognized[current] ?? "") != phrase
    }
    private func recognizeRegion(_ cropped:Data) {
        guard session.copyable,worker==nil,!dirtyOCR,let image=UIImage(data:cropped)?.cgImage else{return}
        let index=session.book.page
        let original=(session.page?.string ?? "")+"\n"+(session.book.recognized[index] ?? "")
        let langs=lang=="auto" ? ["ko-KR","ja-JP","en-US"]:[lang]
        status="\(index+1)쪽 영역 인식 중"
        position=index+1
        worker=Task{@MainActor in
            defer{worker=nil}
            do{
                let found=try await Task.detached(priority:.userInitiated){
                    let output=try ReadingLab.recognize(image,langs:langs)
                    return ReadingLab.newLines(output,comparedTo:original)
                }.value
                try Task.checkCancellation()
                guard !session.library.locked,!session.library.unavailable else{return}
                guard !found.isEmpty else{status="새로 인식한 문장이 없습니다.";return}
                let result=[session.book.recognized[index] ?? "",found].filter{!$0.isEmpty}.joined(separator:"\n")
                guard result.count<=80_000 else{status="쪽당 8만 자까지 저장할 수 있습니다.";return}
                session.book.recognized[index]=result
                phrase=result;current=index
                session.persist()
                status="\(index+1)쪽 인식문에 추가했습니다."
            }catch is CancellationError{status="중단됨"}
            catch{status="선택한 영역을 인식하지 못했습니다."}
        }
    }
    private func extract() {
        guard worker==nil else {return}
        status=""
        do {
            let selected=try StudioRange.parse(range,count:session.total)
            let reading=mode == .ocr
            let langs=lang=="auto" ? ["ko-KR","ja-JP","en-US"]:[lang]
            let target=mode
            let selectedText=session.selecting
            worker=Task { @MainActor in
                defer {worker=nil}
                var collected=[(Int,String)](),used=0
                do {
                    for (n,i) in selected.enumerated() {
                        try Task.checkCancellation()
                        position=n+1
                        guard let p=session.document.page(at:i) else {continue}
                        let native=p.string?.trimmed ?? ""
                        if reading {
                            if !native.isEmpty || session.book.recognized[i] != nil {continue}
                            status="\(i+1)쪽 인식 중"
                            guard let bitmap=p.thumbnail(of:CGSize(width:1600,height:2100),for:.cropBox).cgImage else {continue}
                            let text=try await Task.detached {try ReadingLab.recognize(bitmap,langs:langs)}.value
                            try Task.checkCancellation()
                            if !text.trimmed.isEmpty {
                                session.book.recognized[i]=String(text.prefix(80000))
                                session.persist();current=i;phrase=session.book.recognized[i] ?? ""
                            }
                        } else {
                            let body=selectedOnly && !selectedText.isEmpty ? selectedText:native+(session.book.recognized[i].map{"\n"+$0} ?? "")
                            used+=body.utf8.count
                            if used>6_000_000 {throw StudioIssue.tooLarge}
                            if !body.trimmed.isEmpty { collected.append((selectedOnly ? session.book.page:i,body)) }
                            if selectedOnly {break}
                        }
                        if n%4==0 {await Task.yield()}
                    }
                    if reading {status="인식 완료  \(recognized.count)쪽";return}
                    if collected.isEmpty {throw StudioIssue.empty}
                    if target == .review {
                        let items=collected
                        extracts=await Task.detached {ReadingLab.extracts(items)}.value
                        if extracts.isEmpty {status="분석할 문장이 없습니다."}
                    } else {phrase=collected.map{$0.1}.joined(separator:"\n\n")}
                } catch is CancellationError {status="중단됨"}
                  catch {status=error.localizedDescription}
            }
        } catch {status=error.localizedDescription}
    }
    @ViewBuilder private var commands:some View {
        Section {
            if mode == .ocr {
                Picker("언어",selection:$lang) {
                    Text("한/일/영").accessibilityLabel("한국어, 일본어, 영어").tag("auto")
                    Text("한국어").tag("ko-KR");Text("日本語").tag("ja-JP");Text("English").tag("en-US")
                }
            } else if !session.selecting.isEmpty {Toggle("선택한 구절만",isOn:$selectedOnly)}
            if !selectedOnly {LabeledContent("쪽 범위") {TextField("전체",text:$range).multilineTextAlignment(.trailing).autocorrectionDisabled()}}
            if worker==nil {
                if mode == .ocr {
                    Button("현재 쪽 영역 인식",systemImage:"viewfinder"){
                        outputImage=session.page?.thumbnail(of:CGSize(width:2200,height:2800),for:.cropBox)
                        if outputImage != nil{imageCrop=true}else{status="쪽을 읽지 못했습니다."}
                    }.disabled(dirtyOCR)
                }
                Button(mode == .ocr ? "지정 범위 인식" : mode == .review ? "핵심 문장 찾기":"본문 추출",action:extract).disabled(dirtyOCR)
            } else {
                ProgressView("\(position)쪽 처리 중")
                Button("중단"){worker?.cancel()}
            }
        } footer: {
            if mode == .ocr { Text(dirtyOCR ? "교정문을 저장하거나 취소하세요.":"범위 인식 시 본문이 있는 쪽은 건너뜁니다.") }
            else if !selectedOnly { Text("비워 두면 전체 문서") }
        }
    }
    @ViewBuilder private var review:some View {
        if !extracts.isEmpty {
            Section {
                Toggle("빈칸 문제",isOn:$quiz)
                ForEach(extracts) { x in
                    VStack(alignment:.leading,spacing:9) {
                        Text(quiz && !revealed.contains(x.id) ? x.sentence.replacingOccurrences(of:x.term,with:"▢",options:.caseInsensitive):x.sentence).textSelection(.enabled)
                        HStack {
                            Button("\(x.page+1)쪽"){session.jump(x.page,to:x.term)}
                            Spacer()
                            if quiz {
                                Button(revealed.contains(x.id) ? "가리기":"정답") {if !revealed.insert(x.id).inserted {revealed.remove(x.id)}}
                            } else {Button("번역"){phrase=x.sentence;translate=true}}
                        }.buttonStyle(.borderless)
                        if !quiz {
                            DisclosureGroup("구문 추정") {
                                Text(ReadingLab.bracket(x.sentence)).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                            }
                        }
                    }.padding(.vertical,6)
                }
            } header:{Text("원문 발췌")}
        }
    }
    @ViewBuilder private var bodyText:some View {
        if mode == .ocr && !recognized.isEmpty {
            Picker("인식한 쪽",selection:$current) {
                ForEach(recognized,id:\.self){n in Text("\(n+1)쪽").tag(n)}
            }.onChange(of:current){_,i in phrase=session.book.recognized[i] ?? ""}.disabled(dirtyOCR || worker != nil)
        }
        if mode != .ocr || session.book.recognized[current] != nil {
            Section(mode == .ocr ? "인식문 교정":"본문") {
                TextEditor(text:$phrase).frame(minHeight:180).disabled(worker != nil)
                if mode == .ocr {
                    Button("교정문 저장"){session.book.recognized[current]=String(phrase.prefix(80000));session.persist();status="교정문 저장 완료"}
                        .disabled(phrase.trimmed.isEmpty || !dirtyOCR || worker != nil)
                    if dirtyOCR{Button("교정 취소"){phrase=session.book.recognized[current] ?? ""}}
                }
                HStack {
                    Button("복사"){UIPasteboard.general.string=phrase}
                    Spacer()
                    Button("번역"){translate=true}
                    Spacer()
                    Button("TXT 저장"){export(StudioOutput(Data(phrase.utf8),session.book.title+".txt",.plainText))}
                }.buttonStyle(.borderless).disabled(phrase.trimmed.isEmpty)
            }
        }
        if mode == .text {
            InlinePictures(page:session.book.page,input:session.source,take:export)
            Section("쪽 이미지") {
                Button("현재 쪽 영역 선택",systemImage:"crop"){
                    outputImage=session.page?.thumbnail(of:CGSize(width:2200,height:2800),for:.cropBox)
                    imageCrop=outputImage != nil
                }
            }
        }
    }
    var body:some View {
        Form {
            if mode == .cards { cardSections }
            else {
                commands
                if !status.isEmpty {Text(status).font(.footnote)}
                if mode == .review {review} else {bodyText}
            }
        }
        .onAppear {
            current=session.book.page
            range=String(current+1)
            #if DEBUG
            if mode == .review && CalixScreenshot.page == "review" { range="1-3";extract() }
            #endif
            let chosen=session.selecting
            if mode == .cards {term=String(chosen.prefix(100));sample=chosen}
            else if mode == .ocr {
                if session.book.recognized[current]==nil {current=recognized.first ?? current}
                phrase=session.book.recognized[current] ?? ""
            } else {selectedOnly = !chosen.isEmpty;phrase=selectedOnly ? chosen:(session.page?.string ?? "")+(session.book.recognized[current] ?? "")}
        }
        .onDisappear{worker?.cancel()}
        .interactiveDismissDisabled(dirtyOCR)
        .toolbar{
            if mode == .ocr {
                ToolbarItem(placement:.cancellationAction){
                    Button("닫기"){if dirtyOCR{loseDraft=true}else{session.openPanel=nil}}
                }
            }
        }
        .confirmationDialog("저장하지 않은 교정문을 삭제할까요?",isPresented:$loseDraft,titleVisibility:.visible){
            Button("저장하지 않고 닫기",role:.destructive){session.openPanel=nil}
            Button("계속 교정",role:.cancel){}
        }
        .sheet(isPresented:$translate){ReaderTranslation(text:phrase)}
        .sheet(isPresented:$imageCrop,onDismiss:{
            outputImage=nil
            if let found=cropped{cropped=nil
                if mode == .ocr {recognizeRegion(found)}
                else {export(StudioOutput(found,"Calix \(session.book.page+1).png",.png))}
            }
        }){
            if let outputImage {ImageRegion(image:outputImage,reading:mode == .ocr){bytes in cropped=bytes;imageCrop=false}}
        }
        .fileExporter(isPresented:$send,document:file,contentType:file?.type ?? .plainText,defaultFilename:file?.name){r in
            if case .failure(let error)=r {status=error.localizedDescription}
        }
    }
}

struct ImageRegion:View {
    let image:UIImage
    let reading:Bool
    let save:(Data)->Void
    @State private var region=CGRect(x:0,y:0,width:1,height:1)
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            VStack {
                Text(reading ? "인식할 영역을 드래그하세요.":"저장할 영역을 드래그하세요.").font(.caption)
                Image(uiImage:image).resizable().scaledToFit().overlay {
                    GeometryReader{ g in
                        let box=region.applying(CGAffineTransform(scaleX:g.size.width,y:g.size.height))
                        Rectangle().fill(.blue.opacity(0.14)).overlay(Rectangle().stroke(.blue,lineWidth:2))
                            .frame(width:box.width,height:box.height).position(x:box.midX,y:box.midY)
                            .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance:4).onChanged {d in
                                let r=CGRect(x:d.startLocation.x,y:d.startLocation.y,width:d.translation.width,height:d.translation.height).standardized
                                    .intersection(CGRect(origin:.zero,size:g.size))
                                if !r.isEmpty {region=r.applying(CGAffineTransform(scaleX:1/g.size.width,y:1/g.size.height))}
                            })
                    }
                }
                Button("전체 선택"){region=CGRect(x:0,y:0,width:1,height:1)}
            }.padding().navigationTitle(reading ? "영역 인식":"영역 캡처").navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("취소"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button(reading ? "인식":"저장"){
                        guard let cg=image.cgImage,let crop=cg.cropping(to:region.applying(CGAffineTransform(scaleX:CGFloat(cg.width),y:CGFloat(cg.height)))),
                              let data=UIImage(cgImage:crop).pngData() else {return}
                        save(data)
                    }}
                }
        }
    }
}
