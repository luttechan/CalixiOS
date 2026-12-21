import SwiftUI

struct TransferPrivacy: View {
    var body: some View {
        List {
            Section {
                if let policy = URL(string: "https://luttechan.github.io/calix/privacy/") {
                    Link(destination: policy) {
                        HStack(spacing: 12) {
                            Label("개인정보처리방침", systemImage: "hand.raised")
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.footnote).accessibilityHidden(true)
                        }
                    }
                }
            }
            Section {
                detail("lock.icloud", "선택한 사진만 암호화해 전송합니다. 보내는 기기의 사진은 유지됩니다.")
                detail("checkmark.circle", "수신 기기에 한 장씩 저장한 뒤 전송함에서 바로 삭제합니다.")
                detail("clock.arrow.circlepath", "삭제 중에 연결이 끊기면 다음 동기화나 사진 전송 때 다시 시도합니다. 미수신 사진은 7일 후 만료됩니다.")
            } header: {
                Text("캘린더 사진")
            } footer: {
                Text("전송 전에 만든 PC 백업은 바뀌지 않습니다.")
            }
            Section {
                detail("person.crop.circle", "Calix Account 이메일로 로그인하면 학업 기록, 일반 일기, 시험과 연구 기록, 과수원과 소꿉집 데이터를 Aurora와 동기화할 수 있습니다.")
                detail("heart.text.square", "건강 기록은 Aurora에서 별도로 동의한 경우에만 포함합니다. 비밀 일기, 음원, 문서 원본은 제외합니다.")
                detail("cloud", "계정 동기화에는 Supabase 서울 리전을 사용합니다. 사진 전송함과 동기화 저장소는 별도로 관리합니다.")
            } header: {
                Text("계정 동기화")
            }
            Section {
                detail("iphone", "로그인 정보 삭제와 기기 초기화는 이 iPhone에만 적용됩니다. 서버 기록이나 계정 삭제는 개인정보처리방침의 문의처로 요청하세요.")
            } header: {
                Text("보관 및 삭제")
            } footer: {
                Text("동의 항목은 Aurora의 설정에서 변경할 수 있습니다.")
            }
        }
        .studySurface()
        .navigationTitle("데이터와 개인정보")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detail(_ symbol: String, _ title: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 13) {
            Image(systemName: symbol)
                .foregroundStyle(.mint)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(title).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
        }
        .padding(.vertical, 5)
    }
}
