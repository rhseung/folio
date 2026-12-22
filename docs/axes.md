# 구조 축 세부

AGENTS.md "구조 축" 표의 축마다 지킬 규칙이다. 축에 기능을 얹거나 축을 고칠 때 그 절만 읽는다. 타입 이름이 원본을 가리키고, 여기에는 코드만 보고 알기 어려운 결정을 적는다.

## 액션 `@Action`

앱, CLI, MCP가 같은 선언을 쓴다. CLI 명령은 선언에서 생성하고(`mise run gen-cli`), 생성기가 다루지 못하는 입력만 손 명령(`cli: .manual(reason:)`)으로 쓴다. 쓰는 법은 AGENTS.md "레이어"의 액션 항목에 있다.

## 변경 기록 `HistoryEvent`

사용자나 Claude가 시킨 액션이 문서(`course.json`, 카드 파일, `transcript.json`, `catalog.json`, `settings.json`)를 바꾸면 바뀐 자리의 이전 값과 이후 값을 GIST 폴더의 `.folio/logs/<기기 ID>.jsonl`에 한 줄로 남긴다. 모든 기기가 이 줄을 읽으므로 한 기기가 바꾼 것을 다른 기기에서 되돌릴 수 있다.

- 시킨 실행은 `action.run(ctx)`이 아니라 `ctx.perform(action)`으로 돌리고, 그 전에 `ctx.source`에 시킨 곳을 정한다. `source`가 없으면 남기지 않는다. 앱이 스스로 하는 쓰기(계획 다시 놓기, 파일 등록, 편집기의 자동 저장)는 `workspace.run(액션, automatic: true)`로 돌려 기록에서 뺀다. 남기면 사용자가 바꾼 것이 그 사이에 묻힌다.
- 액션마다 되돌리는 코드를 쓰지 않는다. 기록은 문서의 처음 값과 마지막 값을 견줘 만들고(`HistoryDiff`), ID를 가진 항목은 배열의 순서가 아니라 ID로 가리킨다. 그래서 새 액션도 저절로 기록되고 되돌려진다.
- 되돌리기는 `history undo` 액션이다. 기록한 이후 값과 지금 값이 같을 때만 이전 값을 넣는다(`HistoryRevert`). 그 뒤에 누가 고쳤으면 덮어쓰지 않고 어느 칸이 바뀌었는지 알린다. 다른 자리를 바꾼 뒤의 기록은 남겨 두고 하나만 되돌릴 수 있다. 되돌린 결과도 다른 저장처럼 모델의 규칙으로 검사한다.
- 문서와 함께 파일을 쓰거나 옮긴 변경(`files`)은 되돌리지 않는다. 문서만 되돌리면 파일이 주인 없이 남기 때문이다. 이동은 지금처럼 `moves.jsonl`로 되돌린다.
- 30일(`History.days`)이 지난 기록은 보이지도 되돌리지도 않는다. 로그의 줄은 지우지 않는다.
- 되돌릴 수 없는 이유와 `history list`에는 값을 넣지 않는다. 성적의 변경이 있고, 성적을 숨긴 화면이나 잠금을 풀지 않은 도구에도 나가기 때문이다. 값은 앱의 상세가 성적 잠금을 따라 보인다(`HistoryValue.isGrade`).
- 앱 밖의 Claude(`folio mcp`, 원격)가 바꾼 것은 사용자가 확인을 누를 때까지 오늘 화면에 남는다. 확인도 로그의 한 줄(`HistorySeenEvent`)이라 한 기기에서 누르면 모든 기기에서 사라진다.

## 읽기 `@Query`

항목을 읽는 명령이다. 입력 필드는 액션과 같은 표시(`@Arg`, 종류의 ID)로 쓰고 `read(_:)`가 값을 돌려준다. CLI 명령과 `--json`, `folio run`, MCP 도구(입력 형식, 패널에 여는지 `panel:`, `folio help`의 `phrases:`)가 같은 선언에서 나온다. 사람용 출력은 FolioCLI에 `QueryOutput` 확장(`<명령>-output.swift`)으로 두고, 없으면 컴파일되지 않는다. 쓰기와 달리 `@New`, `Patch`, 문서 전체 필드는 받지 않는다. 선언으로 쓸 수 없는 읽기(화면 밖 렌더, 검사 명령, `link`, `settings show`)만 손 명령이고, `HandRead`에 이유와 패널·사본 표시를 단다(`actions --check`가 본다). 앱의 패널은 선언만 돌리므로 패널에 여는 읽기는 선언으로 둔다. 그림을 주는 읽기는 결과가 `PictureReading`을 따르고, 이 모듈이 못 읽는 검색 색인은 `ActionContext.searches`로 받으며 사본 대신 실제 폴더로 읽는다(`LocalIndexRead`). 명령줄의 모양이 선언과 다르면(`--out`, 여러 낱말) `cli: .manual`로 손 명령을 두고 같은 선언을 부른다.

## 앱 링크 `AppLink`

앱 안의 모든 대상은 `folio://<종류>/<ID>[#page=N|#^블록|#제목|#t=12:30]`이다. 과목의 페이지는 `folio://course/<ID>/<페이지>`, 설정 탭은 `folio://settings/<탭>`이다.

- 종류마다 담는 곳, 받는 앵커, 페이지 경로는 `AppLink.Kind` 한 곳에 있다. 주소 해석, CLI 검사, `Workspace.entry`, 앱의 장소 이름과 아이콘(`place`), 항목이 여는 과목 페이지(`coursePage`), 목록의 고른 행(`selection(of:)`)이 이 표를 읽는다.
- 종류별 `switch`에는 `default:`를 두지 않는다(`kind-default`). 새 종류는 모든 곳이 다룰 때까지 컴파일되지 않아야 한다.
- 앱은 `\.openLink`로만 연다(여는 위치는 여기, 옆 칸, 새 탭, 새 창). 칸마다 `Navigator`가 뒤로·앞으로 기록을 둔다. 새 탭은 macOS 창 탭이 아니라 창이 툴바 줄에 그리는 탭이다(`WindowTabs`, 값은 `TabStrip`).
- 회차, 과제, 시험, 카드, 문제집 링크는 그 목록 페이지를 열고 항목으로 스크롤해 표시한다(`\.linkFocus`, `.linkTarget`). 자료의 쪽은 주소에 실려 기록의 지금 걸음을 고친다.
- 바깥에서 온 `folio://`는 앞에 있는 창의 새 탭에서 열고, 그 탭을 고르며 앱을 앞으로 가져온다.
- 정리 노트 하나의 카드 칸은 `folio://note-cards/<노트 ID>`다. 항목이 아니라 노트에 딸린 보기라서 항목 종류(`ItemKind`)가 없고 노트의 `[[종류:ID]]` 링크로 쓰지 않는다. 과목 화면은 이 주소를 풀기처럼 과목 열 없이 칸 전체에 그린다.
- 정리 노트 하나의 문제집은 `folio://booklet/<노트 ID>/<proof|solve>`다. 문제집의 ID가 아니라 노트와 종류로 가리켜서, 문제집이 아직 없어도 같은 주소가 만들기를 연다. 종류는 앵커가 아니라 경로에 둔다. 창의 기록이 앵커를 빼고 걸음을 견주므로, 앵커에 두면 증명 문제집과 문제풀이 문제집이 한 걸음이 된다. 카드 칸처럼 항목 종류가 없고 과목 열 없이 칸 전체에 그린다.
- 같은 scheme이지만 `AppLink`가 아닌 주소가 둘 있다. 손으로 쓴 `[[제목]]`이 되는 `folio://note/<제목>`은 `[NoteFile].linked`로 찾고(`AppLink.noteTitle`), `folio://action/…`은 Claude 패널의 버튼이라 종류 이름으로 쓸 수 없다(`AppLink.actionHost`).

## 화면 계약 `ScreenView`

모든 화면은 주소 하나를 그리고 전체·칸·좁은 폭(1440·720·390)에서 넘치거나 잘리지 않는다. 주소에서 화면을 고르는 곳은 `Screen(entry)` 하나이고 `ScreenFitTests`가 세 폭을 검사한다. 규칙은 AGENTS.md "화면: 모델과 뷰"에 있다.

## 칸 배치 `PaneLayout`

탭 하나의 칸들(주소, 비율, 초점, 누른 순서)과 접기 규칙이다.

- 칸마다 기록(`Navigator`)과 단계(`CrumbTrail`)가 따로 있고(`TabPanes`), 툴바의 뒤로·앞으로는 초점 칸을 따른다.
- 칸 수에는 한도가 없다. 몇 칸을 펼칠지는 기기가 아니라 그 순간의 칸 줄 폭과 누른 순서만으로 정한다(`PaneLayout.fold`, 칸 최소 폭 360pt). 폭이 줄면 칸을 빼거나 새 탭으로 떼지 않고 양 끝의 묶음(띠 하나)으로 접기만 한다. 다른 기기에서 남긴 배치와 이름 붙인 배치도 칸을 줄이지 않고 연다.
- 폭이 줄면 펼친 칸의 양 끝 중 더 오래 안 누른 쪽이 묶음으로 간다. 묶음에서 칸을 고르면 그 칸까지 펼친 칸들이 가장 짧게 밀려 간다. 손으로 접은 칸만 제자리 빗금 띠로 남는다(`PaneRow`). 자리가 없을 때 옆 칸에서 열면 새 칸이 초점으로 펼쳐지고 반대쪽 끝 칸이 묶음으로 간다.
- 툴바 탭의 폭(`Size.tab` 하나)과 더 보기 메뉴로 갈 탭은 `TabFit`이 정한다.
- Claude는 칸마다가 아니라 탭에 하나다(`WindowClaude`). 맥락에 칸 목록을 초점 칸부터 넣는다(`ContextBuilder.panes`).
- 칸이 둘 이상이고 노트와 녹음이 한 회차의 것인 탭(`PaneLayout.session(in:)`)은 바뀔 때마다 그 회차의 배치로 이 기기에 남는다(`PaneMemory`, `SessionLayoutSaver`). 칸이 하나인 탭이 그 회차의 노트나 녹음을 열거나 수업 시작이 나눠 보기 탭을 열면 남긴 배치로 돌아온다(`PaneMemory.restoring`). 노트 보기 방식도 칸에 함께 남는다(`PaneNotes`). PDF 칸은 폭이 바뀌어도 보던 자리를 지킨다(`SteadyPDFView`).
- 탭 메뉴의 "배치 ▸"가 기본 배치(`PanePreset.builtIn`)와 `settings.json`의 내 배치(`Settings.panePresets`)를 고르고 지금 배치를 저장한다. 수업 시작은 설정에서 고른 배치로 연다(`Settings.classStartPreset`).

## 제안 `ActionProposal`

승인하면 실행할 액션 하나(명령과 입력)와 제안을 만들 때 정한 ID다.

- 새 항목의 ID(`@New`)는 미리 실행에서 정해져 입력에 들어 있다.
- 제안으로 실행한 액션(`ActionContext.proposal`)은 바꾼 과목의 `course.json`(`appliedProposals`)과 기기 로그(`ProposalAppliedEvent`)에 그 ID를 남긴다. 이미 남은 제안은 실행 전에 멈춘다(`ActionContext.refuseAppliedProposal`, `ActionError.applied`). 부르는 쪽은 이것을 적용된 것으로 보고, 패널은 과목 문서에 남은 ID로 다른 기기가 적용한 제안을 적용됨으로 그린다(`Chat.markingApplied`).
- iCloud 충돌 사본은 과목을 읽을 때 항목 ID와 적용한 제안 ID로 합친다(`CourseFile.merged(with:)`, `CourseStore.resolveConflicts`). 같은 항목은 나중에 고친 쪽을 남기므로 액션은 저장할 때 바뀐 항목을 모두 찍는다(`touchChanged`). 합친 사본은 지우지 않고 해결됨으로만 둔다.
- 승인 화면에 보이는 제안은 `FolioDomain`의 `Proposal`이다. 종류(`ProposalKind`)가 묶음(`ProposalGroup`), 넣을 과목을 고르는지(`picksCourse`), 여러 제안을 한 액션으로 합칠 목록 필드(`list`)를 정한다. 승인은 `action`, 무시는 `dismissal`이고, 표시(`ProposalFlag`)가 검토할 것을 알리거나 승인을 막는다(LMS 뷰어 전용).
- 같은 명령의 제안 여럿은 목록 필드를 이어 액션 하나로 승인하고 무시한다(`[Proposal].approvals(in:)`, `dismissals`). 그래서 한 번 묻고, 하나가 막히면 아무것도 쓰지 않는다.
- 제안의 출처는 넷이고, 출처마다 승인하는 곳이 따로 있다. 종류의 묶음(`ProposalKind.group`)이 없는 제안은 LMS 탭에 오지 않는다.
    - LMS(`LMSProposal.proposal`, 승인은 `lms accept`, 무시는 `lms mark`): `ProposalBoard`가 강의실로 묶어 LMS 탭(`folio://lms`)에 모은다. 받은 과제가 LMS와 다른 것(`LMSDifference`)은 과목이 정해져 있어 과목을 고르지 않고, 승인은 `assignment status`나 `assignment set`이다.
    - 대화 파일(`Chat.pending`): 그 대화의 Claude 패널에서 승인하거나 거절한다. Claude는 LMS에 속하지 않아 LMS 탭에 모으지 않는다(사용자 결정). 거절한 제안은 대화 파일에 남고(`ActionProposal.dismissed`) 기다리는 목록에서 빠지며, 되돌리면 다시 기다린다. 거절한 뒤 제안은 앞 제안을 대체하지 않는다. CLI와 MCP는 `proposal list`로 모든 과목의 대화에서 기다리는 제안을 읽는다.
    - 폴더 정리 옮기기(`PlannedMove.proposal`, 검토 표시는 `.review` 표시, 승인은 `cleanup apply`): 자료 화면과 `cleanup plan`이 같은 선언을 읽는다.
    - 공부 초안(`StudyDraft.proposal`, `.folio/drafts/`): 자료에서 뽑은 문제(`problem-set propose`)는 문제 페이지의 알림 카드에서 받거나(`problem-set accept`) 버린다(`problem-set discard`). 초안은 자료마다 하나이고, 다시 뽑으면 앞의 초안을 바꾼다. 소문제들이 함께 딸린 지문은 문제가 아니라 묶음의 `groups`(`ProblemGroup`)에 두고, 그림은 문제지 PDF의 칸(`ProblemRegion`)으로 적어 앱이 PDF에서 잘라 보인다. 받으면 초안을 지우고, 다른 기기가 먼저 받은 초안은 과목 문서에 남은 제안 ID로 거른다.
- 카드 제안은 저장해 두는 제안이 아니다. 카드 만들기 시트가 재료(`CardMaterial`: 정리 노트, 렉처 쪽, 교재), 형식, 개수를 받아(`CardRequest`) 후보를 보이고, 고른 후보만 `card add`로 저장한다. 렉처 쪽과 교재는 단원에 나눈 쪽 구간(`CourseFile.cardPages`)이고, 재료가 정리 노트면 후보마다 그 노트와 절을 잇는다.
- 파일 분류, 자료에서 정보 추출, 렉처 단원 구간 제안은 #90에 남았다. 패널의 제안 단계는 `docs/mcp.md`에 있다.

## 파일 보기 렌더러

`FolioDomain`의 `MaterialFormat`이 확장자로 형식을 정하고(`material show`도 같은 값을 쓴다) `renderer`가 보기를 고른다. `app/platform/materials/file-view/`의 `FileView` 하나가 그린다. PDF는 PDFKit(`PDFPane`), 마크다운은 노트 미리보기, `.tex`·코드·텍스트는 편집기(자료와 노트) 또는 읽기 전용 소스, 이미지와 오디오는 네이티브 보기, 나머지는 같은 칸 안의 Quick Look이고, 그것도 못 보이면 "열 수 없음"과 다른 앱으로 열기다. 자료는 `folio://material` 링크로 자료 탭에서 연다(과제, 문제집, 시험, 단원, 검색이 모두 이 길). 풀이 화면의 문제 쪽과 해설 쪽, 학기의 `_Admin` 파일도 `FileView`로 보인다. 화면이 파일을 따로 열지 않는다.

## 파일 분류 `FileRule`

파일 이름으로 그 파일이 무엇인지 읽는 순서 있는 규칙 표(`FileRule.table`)다. 자료 추측(`MaterialIntake.guess`)과 정리 계획(`CoursePlanner`)이 같은 표를 앞에서부터 읽고, 규칙마다 어느 쪽이 읽는지(`readers`)를 적는다. 주차 낱말(`FileRule.week`, `numbered`)도 함께 쓴다. 과제 종류와 별칭(`AssignmentKind`)은 표 하나(`Settings.assignmentKindTable`)이고 `settings.json`의 `assignmentKinds`로 더하고 고친다(비어 있으면 `AssignmentKind.builtIn`). 자료 추측과 정리 계획은 접두어와 별칭을, 빠른 추가와 과제 폴더 이름(`AssignmentFiles`)은 접두어를 읽는다.

## 설정 항목 `SettingItem`

`settings.json`의 항목마다 키(점 경로), 값의 모양과 허용 범위, 지울 수 있는지, 기본값과 이름(`fallback`, `name`), 설정 화면의 자리(`place`), 단위, 눈금, 켜고 끄는 토글(`switchedBy`), 선택지 이름을 `FolioDomain`에 한 번 적는다.

- `Settings()`의 기본값, 설정 화면, `settings set`의 검사와 MCP 입력 형식, `settings show`가 이 선언을 읽는다. `Settings`에 선언하지 않은 키가 생기면 테스트가 실패한다.
- 켜고 끄기, 숫자, 고르기, 시각, 글 항목은 `SettingBlock`과 `SettingRow`가 선언에서 행으로 그린다. 따로 그리는 항목(배치 목록, 스니펫, 노트 템플릿, 콜아웃 종류 `CalloutList`, 백업 위치)도 선언하고 자리를 적는다.
- 알림 종류는 표 하나(`NotificationSettings`의 `[Kind: Rule]`)이고, 종류마다 칸이 `notifications.<종류>.<칸>` 항목이다. 알림 계획(`NotificationPlan`)과 설정 화면이 같은 표를 읽고, 종류가 어느 칸을 쓰는지는 선언된 항목이 정한다(`Kind.item`).
- 학점 규칙은 `transcript.json`의 값이라 이 표에 없다.

## 자동 완성 메뉴 `CompletionMenu`

편집 보기의 모든 자동 완성(`/` 블록, 콜아웃 종류, 코드 언어, TeX 명령과 환경, AsciiMath 기호, 스니펫, 링크, 수식의 기호 전체 목록)이 이 메뉴 하나다.

- 무엇을 완성할지는 `FolioMarkdown`의 `Completion`이 원문에서 읽고, 메뉴는 캐럿 옆에 하나만 뜬다. 늦게 오는 후보(링크)는 `more`로 더한다.
- 후보는 대소문자를 가리지 않고 거른다. 순서는 맞는 등급(같음, 앞부분, 키워드, 포함)이 먼저이고, 같은 등급 안에서는 친 글자와 대소문자까지 같은 후보가 앞에 선다(`Completion.filter`). 링크 대상은 대소문자까지 같은 제목이 그 과목 묶음의 맨 앞에 선다(`LinkCandidates.order`). 메뉴는 맨 위 후보를 고른 채 뜨므로 `\Delta`를 치고 Tab을 누르면 `\Delta`가 들어간다.
- 수식 기호의 분류와 목록은 `MathSymbols`가 정하고 f(x) 기호 팔레트와 함께 쓴다.
- 링크 후보는 `NoteLinkCompletion`이 검색 색인과 파일에서 찾고, 보일 것과 순서는 `FolioDomain`의 `LinkCandidates`가 정한다.
- 한글 조합 중에는 메뉴, 짝 기호, 목록 이어 쓰기가 끼어들지 않는다.
- 입력 안내 시트(⌘/)는 같은 표를 `InputGuide`로 읽어 상황별로 보인다.
- 지금은 Mac만 있다. iPad 메뉴는 #31이다.

## 노트 문법 `NoteSyntax`, 콜아웃 종류 `CalloutTable`

노트의 확장 문법(대시 목록 항목, 블록 ID, 이스케이프, 위키링크, 맨 주소, 각주)마다 파서 전에 원문을 가리는 법, 편집 보기가 칠할 범위(`SourceSpan`), 그린 HTML을 고치는 법을 `FolioMarkdown`의 목록 하나에 둔다. `ParsedNote`, 편집 보기, `HTMLRenderer`는 목록을 차례로 돌기만 한다. 편집 보기의 맨 주소만 `AppLink`로 읽어야 해서 앱이 목록 뒤에 칠한다. 입힐 속성은 앱의 `SourceStyler`가 종류마다 정한다.

콜아웃 종류는 기본 종류(`CalloutKind.defaults`)에 `settings.json`의 `callouts`를 더한 표다. 편집 보기의 색, 페이지의 CSS(`NoteStyle.callouts`), 번호, 자동 완성, 입력 안내, `note format`이 이 표를 읽는다.

## 항목 메뉴 `ItemCommand`

항목 종류마다 메뉴가 하나다. 무슨 행이 어느 무리(`MenuGroup`)로 서는지는 `FolioDomain`이 데이터와 시각, 연 자리(`MenuHost`)로 정하고(`CourseFile.commands(for:at:host:)`), 앱의 `ItemMenu`가 세 띠로 나눠 그린다. 오른쪽 클릭, ⋯, 검색 결과가 같은 메뉴를 쓰고, 화면의 단추는 같은 행을 `ItemButton`으로 그린다. "편집…"의 시트, "삭제…"의 확인, 파일 추가는 창이 띄운다(`\.itemSheets`). 종류마다 명령은 `<종류>MenuCommand`다(CLI의 명령 타입과 이름이 겹치지 않게 하기 위해서다). 노트·자료·단원·녹음·과목 화면은 페이지 끝의 `⋯`(`PageMenuButton`)로 같은 메뉴를 연다. 노트와 자료의 이름 바꾸기는 그 시트의 이름 칸이다.

## 라이브 시계 `LiveClock`

화면이 그리는 지금 시각이다. 분이 바뀔 때, 앱이 앞으로 오거나 Mac이 깨어날 때 갱신한다. 분 단위로 바뀌는 뷰는 `TimelineView` 대신 `workspace.liveNow`나 `LiveTime`으로 읽는다(`minute-timeline`). 초를 세는 타이머만 `TimelineView`를 쓴다.

## 날짜 표기 `DateTimeText`

날짜를 사람이 읽는 말로 쓰는 규칙이다. 과제 목록, 마감 지난 과제, 오늘 화면, LMS 탭, 빠른 추가, 지난 수업의 날 표시, CLI가 모두 이것을 부르고, 화면은 날을 따로 세거나 꾸미지 않는다.

- 날: "오늘", "내일", "어제", 다가올 일주일 안이면 요일("수요일"), 그보다 멀면 날짜("12/2(수)")다. 지난 날은 어제를 빼고 모두 날짜다("11/25(수)"). 요일만 쓰면 엿새 전의 수요일과 내일의 수요일이 같은 말이 되기 때문이다.
- 시각을 함께 쓰면(`time: true`) 날 뒤에 시각을 붙인다("내일 오후 11:59", "수요일 오후 11:59", "11/25(수) 오후 1:00"). 오늘은 날을 빼고 시각만 쓰고, 한 시간 안이면 시각 대신 "45분 뒤", "3분 전", "지금"이다.
- 12시간제와 24시간제는 Mac의 시각 설정(지금 로케일)을 따른다. 요일 이름은 로케일과 상관없이 한국어다.
- 날은 공부일(하루 경계)로 센다. 일정(회차, 시험)의 자정은 종일 일정이라 시각이 없다고 보고 시각을 쓰지 않으며, 공부일로 바꾸면 전날이 되므로 달력 날짜로 센다.
- 마감(`as: .deadline`)의 자정은 전날이 끝나는 시각이다. 목요일 0:00 마감은 "수요일 자정"으로 쓰고 날도 수요일로 센다. 과제의 급한 정도(`DueUrgency`)와 과목 목록의 가장 가까운 일(`CourseNearest`)도 같게 센다.
- 두 줄로 그리는 곳(과제 목록의 날짜 칸)은 `parts`로 날과 시각을 나눠 받는다. 오늘이면 시각이 위 줄이다.
- 시험은 이 표기 대신 "D-3", "D-day"(`dday`)로 그날까지 남은 날을 센다. 지나면 표시를 지운다.

## 빠른 추가 인식기 `QuickAdd`

빠른 추가 한 줄을 읽는 법이다. 낱말마다 인식기(`lexicon.swift`)가 읽고, 결합 규칙(`grammar.swift`의 `Rule`)이 이웃을 묶고, 해석(`resolve.swift`)이 줄의 구간 `spans`(마감, 과목, 과제 종류와 번호)와 저장할 값을 낸다. 제목은 어느 구간에도 들지 않은 글이다. 칸의 알약과 칸 아래 칩은 `spans`와 그 값만 읽는다. 새 종류(시험, 메모)는 인식기와 `Span.Field`를 하나씩 더한다. Apple의 날짜 인식기는 실제 시계로 읽으므로 표가 못 읽은 나머지에만 쓴다. CLI의 `folio add`도 같은 `QuickAdd.parse`를 쓴다.

## 단축키 `ShortcutTable`

명령마다 ID(`ShortcutID`), 이름, 묶음, 듣는 자리(`Shortcut.Scope`), 바꿀 수 있는지, 키를 `FolioDomain`의 표 하나에 적는다. 앱은 키를 화면에 적지 않고 `CommandButton(id)`(메뉴 막대 명령)과 `.shortcut(id)`로 표에서 읽는다.

- 관례 키(굵게, 기울임, 줄 처음·끝, 확대·축소, 탭과 창 닫기, 설정)도 고정 항목으로 표에 둔다. 무엇이 예약돼 있는지 한 곳에서 보이게 하기 위해서다.
- 자리는 안팎이 있다(`within`). 노트 편집은 앱 전체이면서 글 칸이고 노트 화면이다. 두 자리 중 하나가 다른 쪽 안에 있으면 두 키가 함께 듣고, 그때 같은 키를 쓰면 겹침이다(`ShortcutTable.clashes`). 노트 편집의 ⌘B(굵게)와 `.tex` 편집의 ⌘B(빌드)는 함께 열리지 않아 겹치지 않는다. 기본 표에 겹침이 없는지는 테스트가 본다.
- 한 명령에 키가 여럿일 수 있다. 첫 키가 메뉴에 보이고, 나머지는 같은 명령을 부르는 다른 길이다. 글 칸에 양보하는 키(`yieldsToText`)는 글을 쓰는 칸에 포커스가 있으면 그 칸이 받는다. 뒤로·앞으로의 ⌘←·⌘→가 그렇다. AppKit은 메뉴 키를 글 칸보다 먼저 처리하므로 Mac은 이 키를 메뉴에 두지 않고 `TextYieldingShortcuts`가 받는다. iPad는 메뉴 키를 글 칸보다 늦게 받아 메뉴에 둔다.
- 링크와 항목을 누를 때 함께 누른 키는 `LinkClick`이 여는 자리로 읽는다(⌘ 새 탭(뒤에서), ⌘⇧ 새 탭, ⌘⌥ 옆 칸). `.here`로 여는 모든 링크가 `LinkClicks.current`에서 이 값을 읽으므로 화면이 키를 따로 보지 않는다. web view는 누르기를 비동기로 넘겨 그 키를 직접 넘긴다(`LinkClicks.with`). 터치에서는 항목 메뉴의 열기 옆에 "새 탭에서 열기"와 "옆 칸에서 열기"가 있다(`MenuRow.Kind.open`).
- 키의 차례가 대상의 차례인 명령은 키 여럿을 한 명령에 두고 `.shortcut(id, at:)`로 n번째 키를 n번째 대상에 단다. 문제 풀기의 보기 고르기(1~9)가 그렇다. 문제 풀기와 카드 넘기기의 키는 공부 자리(`.study`)에 두고, 채점·다음·내기는 한 키(⌘↩, `solveGo`)다. 참거짓 카드의 T·F는 문제의 참·거짓과 같은 명령(`solveTrue`, `solveFalse`)을 쓴다. 한 자리의 같은 키는 한 명령이어야 겹치지 않는다. 참·거짓의 T·F처럼 수식 키 없는 키는 이유를 적는 칸이 열릴 때 단추가 꺼져 글 칸과 겹치지 않는다.
- 노트 표의 키(`TableShortcut`)는 `FolioMarkdown`에 있어 아직 이 표에 없다. 설정의 단축키 목록, 키 녹음 검사, 사용자가 바꾼 키(`settings.json`), 팔레트의 키 표시는 #116에 남았다.

## 진행 중인 일 `Jobs`, `RunningButton`

몇 초 걸리는 일(Claude 제안 적용과 모두 적용, 문제집 만들기, 노트와 `.tex` 빌드, LMS 지금 확인)을 시작한 단추는 일이 도는 동안 진행 중으로 보이고 다시 눌리지 않는다. 빠른 액션은 이 축을 쓰지 않고 지금처럼 그 자리에서 돈다.

- 진행 목록은 `Workspace.jobs`(`Jobs`) 하나다. 일은 대상을 이름 짓는 키(`Jobs.Key`: 대화, 노트와 문제집 종류, 과목의 연습 문제집, 빌드할 파일, LMS)마다 하나만 돈다. 같은 키로 다시 시작하면 무시한다. 같은 대상을 바꾸는 다른 단추는 `isRunning(키)`로 끈다.
- 단추는 `RunningButton`이다. 일이 돌면(`Workspace.job(키)`가 주는 `JobRun`) 바로 꺼지고, `Theme.Motion.spinnerDelay`(0.3초)가 지나면 글자 자리에 스피너를 보인다. 글자는 투명하게 남겨 폭이 바뀌지 않는다. `settings.json`의 `stopAfterSeconds`(기본 10초)가 지나면 옆에 멈추기 단추가 선다. 단계와 다음 단계까지 남은 시간은 `FolioDomain`의 `JobStage`가 정한다. 일과 상관없이 단추를 끄는 조건은 `disabled:`로 넘긴다. 밖에 `.disabled`를 걸면 멈추기 단추까지 꺼진다.
- 멈추기는 일의 Task를 취소한다. 일은 기다린 뒤(그림 그리기, 빌드, 네트워크) 쓰기 전에 `Task.isCancelled`를 보고 그만둔다. 빌드는 임시 빌드 폴더에만 쓰고 결과를 두는 액션이 원자적으로 쓰므로 쓰다 만 파일이 남지 않는다. Tectonic처럼 중간에 멈출 수 없는 일은 끝날 때까지 키를 잡고 있고(`stopping`), 그사이 같은 키의 새 일은 시작하지 않는다.
- Claude 패널의 단추는 웹 페이지라 같은 규칙을 CSS로 그린다. 적용하는 제안은 `--wait`만큼 기다렸다가 진행 중을 보이고, 멈추기 링크(`folio://action/stop/…`)도 같은 방법으로 늦게 보인다. 대화의 일이 도는 동안 그 대화의 다른 적용, 거절, 모두 적용은 자리를 지킨 채 꺼진다.

## 그림 스타일 `FigureStyle`

노트 그림(SVG), 위젯, mermaid 도식, 문제집에 다시 그린 문제 그림이 함께 읽는 색(라이트·다크), 선 굵기, 화살촉, 글꼴 역할의 표다. 값을 고칠 곳은 이 표 하나다.

- 그림은 이미지라서 표를 `<style>`과 `<marker>`로 그림 안에 넣고(`NoteFigureFinish`), 위젯과 노트 페이지는 같은 값을 CSS 변수(`FigureStyle.variables`)로 받는다. 그림 엔진(`figure.js`)은 표를 JSON(`engineJSON`)으로 받으므로 JS에 색을 적지 않는다.
- 쓸 때 넣은 `<style>`과 `<defs>`는 id(`styleID`, `defsID`)로 찾아 고쳐 쓸 때 걷어 내고 다시 넣는다. 표를 바꿔도 이미 쓴 그림은 다시 쓸 때만 새 값을 받는다.
- 문제집 그림(`ProblemArt`, `.folio/problem-figures/<문제나 지문 ID>.json`)은 노트 그림과 같은 규칙(`NoteWritingGuide.figureRules`)으로 쓰고 같은 검사(`NoteFigureFinish`)를 거친다. 문제집은 인쇄물이라 라이트 색으로만 PDF로 그린다(`ProblemArt.printPage`). SVG를 PDF로 그리는 일은 WebKit이 한다. 어느 그림을 그릴지는 `ProblemCollectionFiles.sketches` 하나가 정하고, 그리는 쪽은 둘이다.
    - 액션이 직접 빌드할 때는 컨텍스트의 `drawsFigure`로 그린다(`ProblemCollectionFiles.art`). macOS의 CLI가 그 함수를 넣으므로 명령, `folio run`, MCP 도구(제안 단계 포함)가 같은 그림을 넣는다. 그릴 것이 있는데 그 함수가 없는 곳에서는 그림 없는 문제집을 만들지 않고 거절한다.
    - 앱의 그리기(`FigurePDF`)는 비동기라 액션 안에서 부를 수 없다. 그래서 앱은 문제집을 만드는 액션(`CollectionMaking`: `booklet make`, `problem collect`)을 돌리기 전에 `Workspace.prebuilt`로 그림을 그리고 main actor 밖에서 빌드해, 그 PDF를 받은 액션을 실행한다. 문제집 화면과 Claude 패널이 승인한 제안이 이 함수 하나를 쓴다. 앱의 검사(`can`, `refusal`)는 앱을 그릴 수 있는 곳으로 보고, 빌드하지 않은 액션을 그대로 실행하면 액션이 거절한다.
    - 어느 쪽이든 하나씩 그리지 못한 그림은 빼고 어느 문제인지 알린다. 앱은 그 글을 알림으로 보인다.
- 다크의 원색은 OKLCH에서 같은 색조로 밝기를 올리고 채도를 70%로 낮춘 값이다. 이 성질은 테스트가 본다.
