# 버전과 릴리스

버전을 올리거나 릴리스를 만들 때 읽는다. 작업은 `mise run release-notes`, `release-tag`, `release-past`, `release-renumber`, `install-release`이고, 규칙은 `folio-dev`(`sources/tools/dev`)에 있다.

## 버전

- 버전의 원본은 `main`의 `v<X.Y.Z>` 태그다. 어느 커밋의 버전은 그 커밋에 닿는 가장 높은 태그다(`folio-dev version get`). PR마다 상수를 올리면 동시에 열린 PR끼리 충돌하므로 버전을 파일에 두지 않는다.
- 커밋한 `FolioVersion.marketing`은 개발 빌드의 자리표시값(`0.0.0`)이다. 릴리스 빌드(`release.yml`, `install-release`)만 빌드하기 전에 `folio-dev version stamp`로 태그의 버전을 써넣고, 그 변경은 커밋하지 않는다. 앱의 `MARKETING_VERSION`은 `mise run generate`가 이 상수에서 읽어 `.build/version.xcconfig`에 쓰고, CLI(`folio --version`)와 MCP는 이 상수를 그대로 쓴다.
- 빌드 번호는 커밋 수(`git rev-list --count HEAD`)라 파일에 두지 않는다. `main`이 스쿼시 머지뿐이라 머지할 때마다 는다.
- **PR 하나에 버전 하나다.** `## 패치 노트` 절에 항목이 있는 PR마다 그 머지 커밋에서 다음 버전을 릴리스한다. 패치 노트가 없는 PR(리팩터, CI, 문서)은 릴리스하지 않고, 다음 노트 있는 PR의 버전이 그 PR까지 담는다. 머지가 연달아 와서 대기 중인 실행이 취소되어도, 다음 실행이 지난 태그 뒤의 PR을 머지 순서대로 보고 PR마다 따로 낸다(`ReleasePlan.plan`).
- **patch와 minor는 PR마다 Claude가 정한다.** 사용자의 승인을 기다리지 않는다. `feat` 노트가 있는 PR은 `release/minor`와 `release/patch` 라벨 중 하나가 있어야 한다. 기능 목록에 새 줄이 생기는 PR(새 화면, 새 시스템, 새 플랫폼)은 `release/minor`다(`0.5.4` 다음 `0.6.0`). 이미 있는 기능을 넓히거나 다듬는 PR은 `feat`여도 `release/patch`다. PR을 여는 세션이 고르고 매니저가 머지할 때 본다. `fix`와 `change`만 있는 PR은 라벨 없이 patch다.
- minor는 그 기능의 첫 PR에 둔다. 기능 묶음의 끝에 두면 뒤에 올 PR을 알아야 정할 수 있지만, 첫 PR인지는 그 PR만 보고 정할 수 있다. '새 기능' 화면은 patch를 앞선 minor 아래에 접으므로, 그 기능을 다듬은 patch가 그 기능의 minor 아래에 모인다.
- **정하지 않은 PR은 두 곳에서 멈춘다.** PR에서는 `patch notes` 검사가 실패하고, 머지된 뒤에는 `release.yml`의 `plan`이 실패해 그 PR부터 아무 버전도 내지 않는다. 두 라벨이 함께 있어도 정하지 않은 것이다. 머지된 PR에 라벨을 하나로 정하고 `release.yml`을 다시 돌리면(`workflow_dispatch`) 이어서 낸다. 라벨이 없을 때 patch로 넘기던 동안에는 정하는 일이 빠져도 아무것도 실패하지 않아, 0.5.1부터 0.5.56까지 minor가 한 번도 나오지 않았다.
- `feat` 노트가 없는 PR을 minor로 낼 때도 `release/minor`를 붙인다. 노트 없는 PR에 붙이면 다음 노트 있는 PR이 minor가 된다. 머지할 PR이 없으면 `mise run release-tag -- minor`로 바로 낸다.
- major는 사용자 데이터 형식과 기능 범위를 굳히는 1.0에만 올린다(`mise run release-tag -- major`, 사용자 승인 뒤).

## 릴리스 노트

- 원본은 PR 본문의 `## 패치 노트` 절이다(#415, AGENTS.md "PR 전 점검"). 릴리스 본문은 앞 버전의 태그 뒤 머지된 PR의 본문을 릴리스할 때 읽으므로 머지 뒤에 고친 본문도 들어간다. 저장소에는 버전별 노트 파일을 두지 않는다. `mise run release-notes`가 다음 버전과 그 본문을 미리 보인다.
- 스쿼시 커밋은 PR 제목과 PR 본문의 `## 패치 노트` 절만 남긴다. 매니저가 자동 머지를 걸 때 커밋 본문을 정한다(AGENTS.md "이슈와 작업 순서").
- 릴리스 본문은 `## 패치 노트` 제목, 형식 표시(`<!-- folio-patch-notes 2 -->`), 그 버전의 날짜(`<!-- folio-released <ISO 8601> -->`), 종류별 소제목(`### feat`, `### fix`, `### change` 순)으로 묶은 항목 줄, 머지된 PR 목록, 설치 안내 순이다. 본문을 쓰는 일(`PatchNotes.releaseBody`)과 앱이 GitHub Releases API에서 받아 읽는 일(`PatchNotes.releases`)이 `PatchNotes` 한 타입에 있고 `swift test`가 왕복을 검사한다. 앞선 앱이 읽던 줄의 모양을 바꾸면 `PatchNotes.format`을 올린다. 올리면 앞선 앱은 새 릴리스의 항목을 모두 건너뛰므로, 앞선 앱이 모른 채 건너뛰는 줄을 더할 때는 올리지 않는다.
- 릴리스 제목은 `Folio <버전>`이다.
- 버전의 날짜는 그 버전의 마지막 커밋(스쿼시 머지 커밋)의 시각이다. GitHub 릴리스의 게시일은 과거로 돌릴 수 없어서 본문에 적고, 앱은 본문의 날짜를, 없으면 게시일을 보인다. 태그의 시각도 그 커밋의 시각으로 단다.
- 앞 버전은 커밋이 아니라 버전으로 고른다(`ReleasePlan.previous`). 같은 커밋에 patch와 minor 태그가 함께 있어도 노트가 겹치지 않는다. 첫 릴리스(앞선 태그 없음)는 그때까지 머지된 모든 PR을 모은다.

## 릴리스

- `release.yml`은 `main` push마다 두 작업으로 돈다. `plan`(`folio-dev release plan`)이 그 커밋에 닿는 태그 중 게시되지 않은 것과, 지난 태그 뒤에 패치 노트가 있는 PR마다 버전 하나를 고른다. 실행 요약에는 낼 버전과 담긴 PR, 버전을 정하지 않아 계획을 멈춘 PR을 적는다. 그런 PR이 있으면 `plan`이 실패하고 `release`는 돌지 않는다.
- `release`는 고른 버전을 낮은 것부터 하나씩 낸다. 버전마다 그 PR의 머지 커밋을 빌드해 `Folio-<버전>.zip`과 본문을 만들고, 게시 바로 앞에서 태그(그 커밋의 시각)를 달고 GitHub Release를 게시한다. 지난 커밋의 `folio-dev`는 지금 워크플로가 부르는 명령과 옵션이 다를 수 있으므로 `folio-dev`는 실행의 커밋(main)에서 빌드해 쓴다.
- 태그를 빌드 뒤에 달므로 빌드가 실패한 실행은 태그 없이 끝나고, 뒤의 버전도 멈춘다(`fail-fast`). 다시 돌리면 같은 PR부터 같은 번호로 다시 만든다. 태그를 단 뒤 게시하기 전에 멈춘 실행과, 사람이 푸시한 태그(`release-tag`)의 실행이 대기 중에 새 실행에 밀려 취소된 경우는 다음 실행의 `plan`이 게시되지 않은 태그로 찾아 먼저 게시한다. 실행은 하나씩 돈다. 수동 실행(`workflow_dispatch`)도 같은 일을 하므로 밀린 릴리스를 바로 게시할 때 쓴다. 어느 PR의 커밋이 빌드되지 않아 릴리스가 막히면, 사용자 승인 뒤 그 버전을 `release-past`로 노트만 있는 릴리스로 낸다.
- GitHub Release의 Mac 압축본은 서명과 공증이 없다. 자동 업데이트는 TestFlight가 맡는다(아래 "TestFlight", #414).

## 패치 노트 검사

- `patch-notes.yml`이 PR을 열고, 커밋을 올리고, 본문이나 라벨을 고칠 때마다 Linux에서 `.mise/tasks/patch-notes-check`를 돌린다. `app/`이나 `sources/`를 바꾼 PR에 `## 패치 노트` 항목이 없고 `no-patch-notes` 라벨도 없으면 실패한다. 보이는 변화가 없는 PR은 여는 세션이 라벨을 붙인다.
- 같은 검사가 버전을 정했는지도 본다. `feat` 노트가 있는 PR에 `release/minor`와 `release/patch` 중 하나가 없거나, 어느 PR이든 두 라벨이 함께 있으면 실패한다. 릴리스가 바뀐 경로를 보지 않고 본문의 노트로 버전을 내므로, 이 판단은 `app/`이나 `sources/`를 바꾸지 않은 PR에도 한다.
- `patch notes`는 룰셋의 필수 검사가 아니어서 실패한 PR도 머지될 수 있다. 버전을 정하지 않은 채 머지된 PR은 `release.yml`의 `plan`이 막는다("버전").
- Linux에서는 패키지를 빌드할 수 없어 검사가 `PatchNotes.items`의 읽기와 `ReleasePlan.level`의 판단을 셸로 옮겨 둔다. 둘이 같은 본문과 라벨에 같은 답을 내는지 `FolioDevTests`가 본다. 줄의 읽기나 라벨의 판단을 고치면 둘을 함께 고친다.

## 지난 버전 나누기와 다시 매기기

- 버전을 PR마다 올리기 전에 머지된 PR은 `mise run release-past -- <버전> <커밋>`으로 나눈다. 그 커밋에 커밋 시각의 태그를 달고, 앱 없이 노트만 있는 릴리스를 게시한다. 그 커밋의 코드 버전은 태그와 다르므로 빌드하지 않는다. `--dry-run`으로 태그와 본문을 먼저 보고, 낮은 버전부터 차례로 단다. 태그를 달거나 릴리스를 게시하기 전에 사용자 승인을 받는다.
- 이미 낸 버전을 다시 매길 때는 `mise run release-renumber`를 쓴다. `--dry-run`은 지울 태그와 릴리스, 새 버전마다의 커밋과 본문, 그 뒤 `release.yml`이 PR마다 낼 버전을 보인다. `--dry-run` 없이 돌리면 지울 버전의 릴리스와 태그를 지우고, `--past` 버전에 태그를 달아 노트만 게시하고, `--build` 버전에 태그만 단 뒤 `release.yml`을 돌린다. 그 실행이 `--build` 버전을 게시되지 않은 태그로 빌드해 게시하고, 그 뒤의 PR을 하나씩 낸다. 사용자가 dry-run 결과를 승인한 뒤에만 돌린다.
- 자동 릴리스(#535)가 지난 PR 나누기보다 먼저 돌아 v0.1.1이 PR 80여 개를 담았고, 대기 실행이 취소되어 크래시 수집(#543)과 Whisper 메모리 해제(#545)가 다른 버전에 섞였다. 그래서 v0.1.1 이상의 0.1.x(실행하는 시점까지 그 뒤에 나온 것도)를 모두 지우고 #521의 구간대로 다시 매긴다(#557). `--drop 0.1.1-0.1.x`가 그 범위이고, 그동안 `release.yml`이 새 0.1.x를 달지 않도록 실행 중인 `release.yml`이 있으면 멈춘다. 0.2.0은 #449까지(칸 배치 기억과 이름 붙인 배치, 툴바 녹음 캡슐, 항목 메뉴, MCP로 모든 액션), 0.3.0은 #467까지(Claude로 렉처 나누기, 패널의 그림·위젯과 PDF·녹음 읽기, 칸 개수 제한 없앰, `.tex` 빌드), 0.4.0은 #480까지(첫 실행 화면, iPad 틀과 iPhone, LMS 제안함)를 노트만 있는 릴리스로 내고, 0.5.0은 #535까지를 빌드해 낸다. 그 뒤 패치 노트가 있는 PR은 하나에 버전 하나(0.5.1부터)다. dry-run의 마지막 표가 버전마다 그 버전을 낸 PR과 함께 담긴 노트 없는 PR을 따로 보이고, 노트 있는 PR 수와 버전 수를 적는다.

```bash
mise run release-renumber -- --drop 0.1.1-0.1.x --past 0.2.0@449 --past 0.3.0@467 --past 0.4.0@480 --build 0.5.0@535 --dry-run
```

## 설치

- `install-release [-- <ref>]`는 `origin/main`(또는 준 커밋)을 임시 워크트리에 꺼내 그 커밋의 태그 버전을 써넣고 Release로 빌드한 뒤, `/Applications/Folio.app`과 `~/.local/bin/folio`를 바꾸고 워크트리를 지운다. 커밋하지 않은 작업과 다른 세션의 워크트리는 들어가지 않는다. 빌드 단계는 설치할 커밋에 든 이 작업의 사본이 맡는다. 부른 체크아웃이 오래됐으면 그 사본의 빌드 단계도 오래됐기 때문이다(버전을 써넣기 전의 사본이 0.0.0을 설치했다). 끝나면 설치한 앱의 `CFBundleShortVersionString`과 `folio --version`이 태그의 버전인지 보고, 다르면 실패한다. `release.yml`도 빌드한 앱의 버전을 같은 식으로 본다. 실행 중인 `/Applications/Folio.app`만 끄고, 같은 번들 ID의 Debug 앱은 건드리지 않는다.
- 서명은 팀 ID가 있을 때만 팀으로 한다. `FOLIO_TEAM`에 Apple Developer 팀 ID를 두면(임시 워크트리에서도 보이도록 mise 전역 설정 `~/.config/mise/config.toml`의 `[env]`에 둔다) `mise run generate`가 `.build/version.xcconfig`에 팀과 권한 파일(`app/resources/folio.entitlements`, iCloud 컨테이너 `iCloud.me.rhseung.folio`)을 쓰고, Mac 빌드가 프로비저닝 프로파일을 만든다. Xcode의 Settings › Accounts에 그 계정이 들어 있어야 한다. `FOLIO_TEAM`이 없으면 Sign to Run Locally로 서명하고 권한을 넣지 않는다. iCloud 권한은 프로파일 없이 넣으면 macOS가 앱을 띄우자마자 끄기 때문이다. CI와 `release.yml`은 이쪽이다.
- 유료 멤버십이 없는 무료 개인 팀으로도 기기에 넣을 수 있다. iCloud 권한은 유료 팀만 쓸 수 있으므로 `FOLIO_ICLOUD=0`으로 빼고, `me.rhseung.folio`는 한 팀에만 등록되므로 `FOLIO_BUNDLE_ID`로 다른 번들 ID를 준다(`FOLIO_TEAM=<팀 ID> FOLIO_ICLOUD=0 FOLIO_BUNDLE_ID=<번들 ID> mise run install-device`). 이 앱은 7일 뒤 열리지 않아 다시 설치해야 하고, 컨테이너가 없으므로 첫 실행에서 폴더를 Files로 고른다. 두 변수는 그 명령에만 주고 전역 설정에 두지 않는다. Mac 앱의 번들 ID가 바뀌면 기억한 폴더와 설정이 따라오지 않는다.
- `install-device [-- <기기>]`는 지금 체크아웃을 Release로 빌드해 연결한 iPad와 iPhone에 설치한다. 기기마다 그 기기를 destination으로 빌드해서, 처음 보는 기기를 팀에 등록하고 프로파일에 넣는다. 기기는 한 번 케이블로 연결해 이 Mac을 신뢰하고 개발자 모드를 켜 둔다. 커밋한 코드를 넣을 때는 `install-release --devices`로 Mac 앱, CLI와 함께 같은 커밋을 넣는다.
- `upload-testflight`는 지금 체크아웃의 iOS 앱과 Mac 앱을 Release로 아카이브해 TestFlight에 내부 테스트 전용으로 올린다(`method app-store-connect`, `destination upload`, `testFlightInternalTestingOnly`). 배포 서명은 Xcode의 Settings › Accounts에 든 계정으로 Apple이 맡으므로(클라우드 서명) 배포 인증서나 API 키를 따로 두지 않는다. App Store Connect의 앱(`me.rhseung.folio`)에는 자동 배포를 켠 내부 테스트 그룹이 있어서, 올린 빌드는 처리가 끝나면 iPhone, iPad, Mac의 TestFlight 앱이 받는다. 커밋한 코드는 `install-release --testflight`로 이 Mac의 앱, CLI와 같은 커밋을 올리고, 머지 뒤 설치는 이것으로 한다. 같은 빌드 번호(커밋 수)는 플랫폼마다 두 번 올릴 수 없다. CI가 올리지 않는 것은 러너가 매번 새 키체인으로 떠서, 아카이브의 개발 서명에 실행마다 새 인증서를 만들기 때문이다.

## TestFlight로 받는 Mac 앱

2026-12-22에 Mac도 TestFlight로 받기로 정했다(#414). Sparkle, appcast, DMG는 만들지 않는다.

- **App Sandbox.** 업로드 검사는 샌드박스가 없는 Mac 앱을 거절하므로, 팀으로 서명한 Mac의 Release 빌드는 `app/resources/folio-mac.entitlements`(iCloud, `app-sandbox`, `network.client`, `device.audio-input`, `files.user-selected.read-write`, `files.bookmarks.app-scope`, `me.rhseung.folio.shared`의 shared-preference 예외)와 hardened runtime으로 빌드한다(`mise run generate`가 `[sdk=macosx*][config=Release]`로 고른다). iOS와 Mac의 Debug는 `folio.entitlements`를 그대로 쓴다. Debug 앱, 테스트 호스트, 창 스냅숏은 설치한 앱과 bundle ID가 같아서, 샌드박스로 한 번만 돌아도 컨테이너가 생기고 아래의 이전이 개발 실행에서 일어나기 때문이다. 샌드박스에서만 나는 문제는 `install-release`로 설치한 Release 앱이나 TestFlight 빌드에서 확인한다.
- **처음 실행의 이전.** 샌드박스 앱의 `Application Support`와 `UserDefaults`는 `~/Library/Containers/me.rhseung.folio` 안이다. macOS는 컨테이너를 처음 만들 때 `app/resources/container-migration.plist`대로 `Application Support/Folio`(녹음 복구, Whisper 모델, 진단 보고)를 옮기고, 설정 파일을 컨테이너의 `Library/Preferences` 제자리로 옮긴다. cfprefsd가 도메인을 먼저 기억하면 옮긴 값이 보이지 않을 수 있어서, 앱은 처음 한 번 그 파일을 경로로 읽어 없는 키만 `UserDefaults`에 넣는다(`LocalFolders.importUnsandboxedDefaults`). 이름을 바꿔 옮기는 두 칸 배열은 쓰지 않는다. 빌드 672에서 원래 자리의 파일만 없애고 앱이 찾는 곳에 두지 않았다. 이전은 컨테이너를 만들 때 한 번뿐이므로, 다른 빌드가 먼저 컨테이너를 만들었으면 Finder에서 그 컨테이너를 지운 뒤 실행해야 이전이 돈다. 캐시(검색 색인, LMS 스냅숏, Tectonic 번들)는 옮기지 않고 다시 만든다. CLI는 컨테이너 안을 읽지 못하므로(macOS가 다른 앱의 컨테이너를 막는다) 앱은 연 폴더의 경로를 샌드박스 밖의 설정 도메인 `me.rhseung.folio.shared`에도 남기고, CLI는 이것을 옛 `me.rhseung.folio`보다 먼저 읽는다.
- **번들 ID를 바꿀 때.** 시스템은 번들 ID가 다르면 다른 앱으로 본다. 샌드박스 컨테이너, 설정, 키체인 항목, 마이크 권한이 이어지지 않고, App Store Connect에도 앱을 새로 등록해야 한다. `com.rhseung.folio`에서 옮길 때(#126) 앱에 이전 코드를 넣지 않았다. 새 앱을 처음 띄우기 전에 옛 컨테이너의 `Application Support/Folio`와 설정 파일을 샌드박스 밖의 제자리(설정 파일은 새 번들 ID 이름)에 복사해 두면 위의 "처음 실행의 이전"이 새 컨테이너로 옮긴다. 옛 GIST 폴더를 가리키는 `folio.gistBookmark`와 `folio.gistPath`는 복사본에서 뺀다. 새 iCloud 컨테이너로 폴더를 복사할 때는 최상위 `.folio`를 마지막에 복사한다. 앱이 `transcript.json`을 보고 GIST 폴더로 판단하므로(`CloudContainer.holdsGIST`), 먼저 복사하면 덜 복사된 폴더를 연다.
- **고른 폴더.** 샌드박스 앱은 보안 범위 북마크(`FolderBookmark`)여야 다시 실행한 뒤 고른 폴더에 접근한다. 옛 북마크로 연 GIST 폴더는 열리면 새 북마크로 다시 쓴다. 백업 폴더는 설정에서 한 번 다시 골라야 하고, 그 전에는 컨테이너 안의 `~/Backups/Folio/auto`에 쌓는다.
- **CLI.** `mise run cli-zip`이 CLI 폴더(실행 파일과 리소스 번들)를 `.build/cli/folio-cli.zip`으로 묶고, Mac 앱이 이것과 `install-cli.sh`를 Resources에 담는다(`upload-testflight`가 압축본을 만든 뒤 프로젝트를 만든다). 압축본이 없는 빌드(개발, CI)는 CLI 없이 빌드되고, 설정은 "이 빌드에는 CLI가 없음"을 보인다. 첫 실행 설정의 CLI 단계와 설정의 정보 묶음에서 "복사하고 터미널 열기"를 누르면 앱이 명령(`/bin/bash '<앱>/Contents/Resources/install-cli.sh'`)을 복사하고 Terminal을 띄운다. 사용자가 붙여 넣으면 Terminal의 셸이 `~/.local/lib/folio`에 풀고 `~/.local/bin/folio` 링크를 만든다. 앱이 띄운 프로세스는 샌드박스를 물려받으므로 앱이 스크립트를 직접 돌리지 않고, Terminal은 샌드박스 앱이 열게 한 스크립트를 "특정 문서 또는 URL을 열 수 없습니다"로 거부하므로 스크립트를 Terminal에 넘기지도 않는다(0.10.4 (674)에서 확인). CLI는 실행될 때 `/Applications/Folio.app`의 버전과 자기 버전이 다르면 같은 스크립트로 다시 풀고 다시 실행한다(`CLIUpdate`). 자리표시 버전(`0.0.0`)이거나 `~/.local/lib/folio` 밖에서 도는 CLI는 바꾸지 않는다. 앱이 직접 풀지 않는 것은 샌드박스 앱이 쓴 파일에 격리 표시가 붙어 ad-hoc 서명 CLI가 실행하자마자 죽기 때문이다. 셸이 풀면 표시가 붙지 않으므로 Developer ID 서명과 공증이 필요 없다. 스크립트는 설치한 버전을 앱이 읽을 수 있는 `~/Library/Application Scripts/me.rhseung.folio/cli-version`에 남긴다.
- **App Store 공개 출시는 Mac만 막힌다.** 앱이 실행 파일을 설치하게 하는 것은 App Store 심사 규칙에 어긋난다. 내부 TestFlight는 심사가 없다.
- 지금 체크아웃을 그대로 설치하는 `install-mac`과 Xcode에서 바로 빌드한 앱은 버전이 자리표시값(`0.0.0`)이다. 새 기능 화면은 지금 버전까지의 릴리스만 보이므로 이 빌드에서는 늘 비어 있고, 고장이 아니다. 화면을 확인할 때는 `Workspace.scenario`의 견본 릴리스로 그린다(`mise run render`).
