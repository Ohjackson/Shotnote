# Shotnote

아이폰에서 캡처를 공유해 수정 요청 코멘트를 남기고, 맥에서 여러 건을 골라 채팅에 한 번에 붙여넣는 개인용 앱.

## 빌드

Xcode와 XcodeGen이 필요하다.

```sh
xcodegen generate
open Shotnote.xcodeproj
```

- 아이폰: `ShotnotePhone` 스킴 (공유 확장 포함)
- 맥: `ShotnoteMac` 스킴
- 테스트: `xcodebuild test -project Shotnote.xcodeproj -scheme ShotnoteTests -destination 'platform=macOS'`
- 아이콘 다시 만들기: `swift scripts/make-icon.swift`

Debug 빌드에서는 환경 변수로 화면을 확인할 수 있다.

- `SHOTNOTE_ROOT`: 저장 폴더 바꾸기
- `SHOTNOTE_NO_SYNC=1`: CloudKit 사용 안 함

## 구조

- `Shared/` 데이터, 저장소, CloudKit 변환, 병합 판단, 작성 화면
- `Shared/App/` 동기화 엔진과 화면 상태 (앱만 사용)
- `Phone/` 아이폰 앱
- `Share/` 공유 확장
- `Mac/` 맥 앱
- `Tests/` 단위 테스트

항목은 `notes/<uuid>/` 폴더 하나에 `note.json`과 이미지로 저장한다. 아이폰은 App Group, 맥은 `~/Library/Application Support/Shotnote`를 쓴다.

## 동기화

iCloud private 데이터베이스의 `Notes` 존에 `CKSyncEngine`으로 동기화한다. 같은 항목이 양쪽에서 바뀌면 더 나중에 수정한 쪽을 쓴다.

앱을 열 때는 마지막으로 받은 위치(`zone-token`) 이후의 변경을 서버에 직접 확인한다. `CKSyncEngine`만 쓰면 푸시를 놓친 동안의 변경을 받지 못한다.

공유 확장은 먼저 기기에 저장한 뒤 한 번 올려 본다. 올리지 못한 항목은 앱을 다음에 열 때 올린다.
