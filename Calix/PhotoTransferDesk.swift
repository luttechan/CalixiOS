import SwiftUI

struct PhotoTransferDesk:View {
    let library:CalixLibrary
    let deliver:(PhotoWork)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var day=""
    @State private var selection:Set<UUID> = []
    @State private var thumbs:[UUID:UIImage]=[:]
    @State private var loaded=false
    private var days:[String]{(library.data.studyPrints ?? [:]).compactMap{ $0.value.isEmpty ? nil:$0.key }.sorted(by:>)}
    private var ids:[UUID]{library.data.studyPrints?[day] ?? []}
    private var grid:[GridItem]{[GridItem(.adaptive(minimum:122,maximum:208),spacing:12)]}
    private func load()async{
        let ids=self.ids
        loaded=false;thumbs=[:];selection.removeAll()
        #if DEBUG
        if CalixScreenshot.page=="photo" {
            let pictures=["route-clearing.png","route-creation-stars.webp","route-reentry.png","route-creation-garden.webp"]
            for (id,name) in zip(ids,pictures){thumbs[id]=CottagePictures.fetch(name,maxWidth:480)}
            selection=Set(ids.prefix(2))
            loaded=true
            return
        }
        #endif
        let values=await Task.detached(priority:.userInitiated){ids.compactMap{id->(UUID,Data)? in
            guard let data=try? CalixDisk().photo(id),let small=try? CalixDisk.jpeg(data,limit:480) else{return nil}
            return (id,small)
        }}.value
        guard !Task.isCancelled else{return}
        thumbs=Dictionary(values.compactMap{(id,data) in UIImage(data:data).map{(id,$0)}},uniquingKeysWith:{a,_ in a})
        loaded=true
    }
    @ViewBuilder private var gallery:some View{
        if days.isEmpty{
            ContentUnavailableView("등록된 사진이 없습니다",systemImage:"photo.on.rectangle",
                                   description:Text("학습 달력에서 사진을 추가하세요.")).frame(minHeight:300)
        }else{
            HStack{
                Picker("날짜",selection:$day){
                    if day.isEmpty{Text("날짜 선택").tag("")}
                    ForEach(days,id:\.self){key in Text(key).tag(key)}
                }.pickerStyle(.menu).tint(.mint)
                Spacer()
                Text("\(selection.count) / 4").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }.padding(.horizontal,6).frame(minHeight:48)
             .background(.quaternary,in:RoundedRectangle(cornerRadius:16))
            if !loaded{ProgressView().frame(height:160)}
            else{
                LazyVGrid(columns:grid,spacing:12){
                    ForEach(Array(ids.enumerated()),id:\.element){index,id in
                        let chosen=selection.contains(id)
                        Button{
                            if chosen {selection.remove(id)}
                            else if selection.count<4 {selection.insert(id)}
                        }label:{
                            Color.secondary.opacity(0.1).aspectRatio(1,contentMode:.fit)
                                .overlay{
                                    if let thumb=thumbs[id]{Image(uiImage:thumb).resizable().scaledToFill()}
                                    else{Image(systemName:"exclamationmark.triangle")}
                                }.clipShape(RoundedRectangle(cornerRadius:18))
                                .overlay(alignment:.topTrailing){
                                    Image(systemName:chosen ? "checkmark.circle.fill":"circle").font(.title2)
                                        .foregroundStyle(chosen ? Color.black:.white,chosen ? Color.mint:.clear)
                                        .background(Circle().fill(chosen ? Color.mint:.black.opacity(0.44)))
                                        .padding(10)
                                }
                                .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(chosen ? Color.mint:.clear,lineWidth:3))
                        }.buttonStyle(.plain).disabled(thumbs[id]==nil || (!chosen && selection.count>=4))
                         .opacity(!chosen && selection.count>=4 ? 0.45:1)
                         .accessibilityLabel("\(index+1)번째 사진").accessibilityAddTraits(chosen ? [.isSelected]:[])
                    }
                }
                if ids.count>4{Text("Aurora는 하루에 4장까지 저장합니다.").font(.footnote).foregroundStyle(.secondary)}
                if ids.count>thumbs.count{Text("일부 사진을 읽을 수 없습니다.").foregroundStyle(.orange).font(.footnote)}
            }
        }
    }
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:18){
                Label("iPhone   →   Aurora",systemImage:"desktopcomputer").font(.headline)
                gallery
                Label("받은 기기에 저장되면 서버에서 삭제됩니다. 미수신 사진은 7일 후 만료됩니다.",
                      systemImage:"lock.shield").font(.footnote).foregroundStyle(.secondary)
            }.padding(20)
        }
        .safeAreaInset(edge:.bottom){
            Button{
                let chosen=ids.filter(selection.contains)
                guard !chosen.isEmpty,chosen.count==selection.count else{return}
                deliver(.send(day,chosen));dismiss()
            }label:{
                Label("선택한 사진 보내기",systemImage:"arrow.up.circle.fill").font(.headline).foregroundStyle(selection.isEmpty ? Color.secondary:.black).frame(maxWidth:.infinity,minHeight:38)
            }.buttonStyle(.borderedProminent).tint(.mint)
             .disabled(!loaded || selection.isEmpty || !selection.isSubset(of:Set(ids)) || library.locked).padding().background(.bar)
        }
        .navigationTitle("캘린더 사진").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItem(placement:.cancellationAction){Button("닫기"){dismiss()}}}
        .onAppear{if day.isEmpty{day=days.first ?? ""}}
        .task(id:day){await load()}
    }
}
