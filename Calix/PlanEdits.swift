import SwiftUI

struct PlanColor:View{
    @Binding var row:DeskRow
    let fallback:String
    static let ids=["mint","sky","rose","amber","iris","lemon"]
    static let paints=[Color.mint,.cyan,.pink,.orange,.purple,.yellow]
    static let labels=["민트","하늘","장미","주황","보라","레몬"]
    var body:some View{
        HStack {
            ForEach(0..<6,id:\.self){i in
                let key=Self.ids[i]
                let selected=(row["color"]?.string ?? fallback)==key
                Button{row["color"] = .text(key)}label:{
                    Circle().fill(Self.paints[i]).frame(width:26,height:26)
                        .overlay{if selected{Image(systemName:"checkmark").bold().font(.footnote).foregroundStyle(.black)}}
                        .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.borderless).accessibilityLabel(Self.labels[i])
                    .accessibilityAddTraits(selected ? .isSelected:[])
            }
        }
    }
}
struct PlanSteps:View{
    @Binding var row:DeskRow
    @State private var text=""
    private var steps:[DeskValue]{row["steps"]?.array ?? []}
    private func change(_ i:Int,_ fn:(inout DeskRow)->Void){
        var list=steps
        guard list.indices.contains(i) else{return}
        var step=list[i].object
        fn(&step)
        list[i] = .map(step)
        row["steps"] = .list(list)
    }
    var body:some View {
        let list=steps
        ForEach(list.indices,id:\.self){i in
            let step=list[i].object
            HStack{
                Button{change(i){$0["done"] = .flag(!step.yes("done"))}}label:{
                    Image(systemName:step.yes("done") ? "checkmark.circle.fill":"circle").font(.title3)
                }.buttonStyle(.borderless).accessibilityLabel("단계 완료 전환")
                TextField("할 일",text:Binding(get:{step.field("text")},set:{v in change(i){$0["text"] = .text(String(v.prefix(96)))}}))
                Spacer()
                Button(role:.destructive){
                    var copy=steps
                    if copy.indices.contains(i){copy.remove(at:i);row["steps"] = .list(copy)}
                }label:{Image(systemName:"minus.circle")}.buttonStyle(.borderless).accessibilityLabel("단계 삭제")
            }
        }
        if steps.count<50{
            HStack{
                TextField("새 단계",text:$text)
                Button("추가"){
                    row["steps"] = .list(steps+[.map(["text":.text(text.trimmed),"done":.flag(false)])])
                    text=""
                }.buttonStyle(.borderless).disabled(text.trimmed.isEmpty || text.count>96)
            }
        }
    }
}
struct BookExcerpts:View {
    let library:CalixLibrary
    let book:DeskRow
    @State private var query=""
    @State private var draft:Excerpt?
    private var entries:[DeskRow]{
        library.desk.items("quote").filter{
            $0.field("book")==book.field("id") && (query.isEmpty || $0.field("text").localizedCaseInsensitiveContains(query))
        }.sorted{a,b in a.yes("star") != b.yes("star") ? a.yes("star"):a.number("page")<b.number("page")}
    }
    private struct Excerpt:Identifiable{
        var row:DeskRow
        var id:String {row.field("id")}
    }
    var body:some View{
        List{
            if entries.isEmpty { ContentUnavailableView("저장한 구절 없음",systemImage:"quote.opening") }
            ForEach(entries,id:\.self){record in
                Button{draft=Excerpt(row:record)}label:{
                    VStack(alignment:.leading,spacing:10){
                        Text(record.field("text")).lineSpacing(3).lineLimit(8)
                        HStack{
                            if record.yes("star"){Image(systemName:"star.fill").foregroundStyle(.yellow)}
                            if record.number("page")>0{Text("\(record.number("page"))쪽")}
                            Text(record.field("day"))
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.padding(.vertical,5).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(.plain).contextMenu{ShareLink(item:record.field("text"))}
            }
        }
        .navigationTitle(book.field("title")).navigationBarTitleDisplayMode(.inline)
        .searchable(text:$query,prompt:"구절 검색")
        .toolbar{
            ToolbarItem(placement:.primaryAction){Button{
                draft=Excerpt(row:["id":.text(deskID()),"book":.text(book.field("id")),"day":.text(deskDate(.now))])
            }label:{Label("구절 추가",systemImage:"plus")}.disabled(library.desk.items("quote").filter{$0.field("book")==book.field("id")}.count>=500)}
        }
        .sheet(item:$draft){entry in ExcerptForm(library:library,book:book,row:entry.row)}
    }
}
private struct ExcerptForm:View{
    let library:CalixLibrary
    let book:DeskRow
    @State var row:DeskRow
    @State private var deleting=false
    @Environment(\.dismiss) private var dismiss
    private var invalid:Bool{row.field("text").trimmed.isEmpty || row.number("page")<0 || row.number("page")>1000000 || (book.number("total")>0 && row.number("page")>book.number("total"))}
    private var exists:Bool{library.desk.items("quote").contains{$0.field("id")==row.field("id")}}
    private func finish(_ remove:Bool){
        var q=row
        if !exists {q["readingDate"]=q["day"]}
        if library.revise({$0.save("quote",q,delete:remove)}){dismiss()}
    }
    var body:some View{
        NavigationStack{
            Form{
                Section(book.field("title")){
                    TextEditor(text:Binding(get:{row.field("text")},set:{row["text"] = .text(String($0.prefix(1500)))})).frame(minHeight:180)
                    HStack{Text("쪽수");TextField("0",value:Binding(get:{row.number("page")},set:{row["page"] = .whole($0)}),format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)}
                    Toggle("즐겨찾기",isOn:Binding(get:{row.yes("star")},set:{row["star"] = .flag($0)}))
                }
                if exists{Button("구절 삭제",role:.destructive){deleting=true}}
            }.navigationTitle("책 속 한 줄").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("취소"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("저장"){finish(false)}.disabled(invalid)}
            }.confirmationDialog("구절을 삭제할까요?",isPresented:$deleting,titleVisibility:.visible){Button("삭제",role:.destructive){finish(true)}}
        }
    }
}
