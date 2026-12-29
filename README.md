# Shotnote

아이폰에서 캡처를 공유해 수정 요청을 적어 두고, 맥에서 여러 건을 골라 채팅에 한 번에 붙여넣는 앱.

1. 아이폰에서 캡처하고 공유 버튼에서 Shotnote를 골라 코멘트를 저장한다.
2. iCloud로 맥에 동기화된다. 서버와 로그인은 없다.
3. 맥에서 골라 복사하고 채팅에 붙여넣는다.
   - 채팅에 넣기: 고른 앱(Claude, Codex)의 입력창에 이미지와 글을 차례로 붙여넣는다. 손쉬운 사용 권한이 필요하다.
   - 채팅용으로 복사: 이미지 파일과 글. 채팅 앱에 따라 이미지만 들어갈 수 있다.
   - 파일 경로로 복사: 글과 이미지 파일의 경로.

## 빌드

iOS 17, macOS 14 이상. Xcode와 [XcodeGen](https://github.com/yonaskolb/XcodeGen)이 필요하다.

```sh
xcodegen generate
open Shotnote.xcodeproj
```

`ShotnotePhone`(아이폰)과 `ShotnoteMac`(맥) 스킴을 실행한다. 직접 빌드하려면 `project.yml`과 `Shared/AppEnvironment.swift`의 팀 ID, 번들 ID, iCloud 컨테이너, App Group을 자신의 것으로 바꾼다.
