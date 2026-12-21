import SwiftUI

extension StudyDeskData {
    var iPhoneCompanion: String {
        guard let room = localRoom, !room.hasPC else { return "clone" }
        return room.who == "gana" ? "gana" : "clone"
    }

    // Device rooms never mutate connectedRoom, companionID, edits or account credentials.
    mutating func chooseOnThisPhone(_ id: String) {
        guard id == "clone" || id == "gana" else { return }
        var room = localRoom ?? Cottage()
        guard !room.hasPC else { return }
        room.select(id)
        guard room.who == id else { return }
        localRoom = room
        deviceOrchardActive = true
    }
}

struct VesperCompanions: View {
    let library: CalixLibrary
    @State private var failed = false
    @State private var greeting = FriendBeat()
    @State private var idle = FriendBeat()
    @State private var greeted = ""
    private var paired: Bool { library.desk.connectedRoom != nil }
    private var onPhone: Bool { !paired || library.desk.deviceOrchardActive == true }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Label("iPhone 과수원", systemImage: "iphone")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                choice("clone", title: "클로네", landscape: "orchard")
                choice("gana", title: "가나", landscape: "river")
                if failed {
                    Label("선택을 저장할 수 없습니다.", systemImage: "exclamationmark.circle")
                        .font(.subheadline).foregroundStyle(.orange)
                }
                if paired {
                    Text("iPhone 과수원의 방과 호감도는 이 기기에만 저장됩니다.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Divider().padding(.vertical, 4)
                    NavigationLink {
                        AssistantChoice(library: library)
                    } label: {
                        HStack {
                            Label("Aurora 연동 과수원", systemImage: "desktopcomputer")
                            Spacer()
                            if !onPhone { Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint) }
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                        }.frame(minHeight: 50).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .studySurface()
        .navigationTitle("어시스턴트")
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .onAppear {
            if onPhone && library.desk.iPhoneCompanion == "gana" {
                CalixScreenshot.ready("companion")
            }
        }
        #endif
    }

    private func choice(_ id: String, title: LocalizedStringKey, landscape: String) -> some View {
        let chosen = onPhone && library.desk.iPhoneCompanion == id
        let clip = RoundedRectangle(cornerRadius: 23, style: .continuous)
        return Button {
            if !chosen {
                let saved = library.revise { $0.chooseOnThisPhone(id) }
                guard saved, library.desk.iPhoneCompanion == id else { failed = true; return }
            }
            failed = false
            greeted = id
            greeting = FriendBeat(action: "greet")
        } label: {
            VStack(spacing: 0) {
                Color.black.frame(height: 180)
                    .overlay {
                        PlaceArt(key: landscape, limit: 900).scaledToFill()
                    }
                    .clipped()
                    .overlay(alignment: .bottom) {
                        CottageFriend(who: id, beat: greeted == id ? greeting : idle, size: 120)
                            .padding(.bottom, 8)
                            .accessibilityHidden(true)
                    }
                HStack(spacing: 14) {
                    Text(title).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .font(.title2).foregroundStyle(chosen ? Color.mint : Color.secondary)
                        .accessibilityHidden(true)
                }.padding(.horizontal, 18).padding(.vertical, 14)
            }
            .background(.regularMaterial)
            .clipShape(clip)
            .overlay { clip.strokeBorder(chosen ? Color.mint : Color.secondary.opacity(0.16), lineWidth: chosen ? 2 : 1) }
            .contentShape(clip)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
