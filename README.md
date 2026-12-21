# Calix Vesper

iPhone용 Calix 학습 플래너. iOS 17 이상.

[Vesper 0.5.9 다운로드](https://github.com/luttechan/CalixiOS/releases/tag/v0.5.9)　/　[Windows용 Aurora 1.10.3](https://github.com/luttechan/Calix/releases/tag/v1.10.3)

GitHub 배포 파일은 **미서명 IPA**입니다. iPhone에 설치하려면 앱과 CalixToday 위젯에 서명하고 같은 App Group을 지정해야 합니다.

| 메뉴 | 주요 기능 |
| --- | --- |
| 홈과 일정 | 시계, 수업, 과제, 마감, 체크리스트, 시간표, 학점, 수강신청 계획 |
| 학습 | 집중 타이머, 소리, 모의고사, 학습 달력, 기록 카드 |
| 플래너 | 메모, 습관, 독서, 식단, 수면, 복약 |
| 연구실 | 문헌 관리, 연구 노트, arXiv 검색, 관계도, Scholar |
| Interpreter | PDF 편집, 검색, OCR, 필기, 복습, EPUB, DOCX, TXT 열람 |
| 별빛 과수원 | 과일 육성, 어시스턴트, 소꿉집, 지도, 수집, 합성, 강화 |

**더 보기**에서 메뉴를 검색할 수 있습니다. 자주 쓰는 항목은 **바로 가기 → 편집**에서 네 개까지 고정합니다.

## 학습 어시스턴트

**설정 → 별빛 과수원 → 어시스턴트**에서 클로네와 가나를 선택합니다. iPhone 과수원의 방과 호감도는 이 기기에만 저장됩니다. **Aurora 연동 과수원**은 PC와 연결한 별도 공간으로, 기존 설치와 인증 기준을 유지합니다. 어시스턴트 선택은 서로 영향을 주지 않습니다.

## CalixCloud

1. Aurora의 **설정 → 기기 연동**에서 Calix Account로 로그인한 뒤 **Vesper 동기화**를 선택합니다.
2. iPhone의 **더 보기 → CalixCloud**에서 같은 계정으로 로그인하고 Aurora의 연결 키를 스캔합니다.
3. iPhone에서 **동기화**를 누릅니다. PC에서 다시 **Vesper 동기화**를 실행하면 iPhone에서 작성한 변경 사항을 반영합니다.
4. 충돌한 항목은 **검토할 변경 사항**에서 확인합니다.

건강 기록은 Aurora에서 별도로 동의한 경우에만 동기화합니다. 사진, 비밀 일기, 문서 원본과 음원은 일반 동기화에서 제외됩니다. 양쪽에서 읽기 위치 공유를 켜고 같은 파일을 열면 PDF 진도를 이어받습니다.

### 캘린더 사진

사진 전송은 [서버 전송함 설정](https://github.com/luttechan/Calix/blob/v1.10.3/supabase/migrations/202612210002_photo_transit.sql)이 완료된 환경에서 사용할 수 있습니다.

최초 동기화 이후 **캘린더 사진**에서 날짜와 사진을 선택합니다. 반대쪽 기기에서 **받기**를 누르면 해당 날짜의 학습 달력에 저장합니다.

* 암호화한 사진을 전송함에 임시 보관합니다. 두 기기가 동시에 접속할 필요는 없습니다.
* 수신 기기에서 저장을 확인하면 한 장씩 전송함에서 삭제합니다. 미수신 사진은 7일 뒤 만료됩니다.
* 해당 날짜에 빈자리가 없으면 수신을 보류합니다. Aurora는 하루 4장, Vesper는 하루 6장까지 저장합니다.
* 전송한 기기의 원본은 유지됩니다. 전송함과 기존 PC 백업은 별도로 관리합니다.

## 같은 Wi-Fi에서 직접 연동

Aurora **설정 → 기기 연동 → QR 생성**에서 발급한 QR을 Vesper **더 보기 → Aurora 연동**으로 읽습니다. 두 기기의 확인 코드가 일치하면 PC에서 승인합니다. 이 QR과 CalixCloud용 연결 키는 용도가 다릅니다.

## 빌드와 점검

Xcode 26 이상에서 `Calix.xcodeproj`를 열고 `Calix` 스킴을 실행합니다. 앱과 위젯은 `CalixVersion.xcconfig`의 버전과 빌드 번호를 공유합니다. 선택 번역은 iOS 17.4 이상에서 지원합니다.

[시뮬레이터 검사](https://github.com/luttechan/CalixiOS/actions/workflows/calix-ios.yml)는 테스트 계정과 가상 자료로 화면과 저장 동작을 검증합니다. 운영 계정과 실기기에서의 동작은 별도로 확인합니다.
