# 화면 확인

화면을 바꾸면 바꾸기 전과 후를 같은 상황으로 그려 비교한다. 먼저 화면 밖 렌더로 보고, 렌더가 그리지 못하는 것은 창 스냅숏으로 본다. PR에 그림을 붙이는 법은 AGENTS.md "PR 전 점검"에 있다.

## 화면 밖 렌더

- `mise run render`가 `FolioFixtures`의 상황(`Scenario`: 수업이 꽉 찬 날, 시험이 한 달 안에 여섯 개 몰린 날, 한가한 토요일, 빈 학기)마다 모든 페이지와 시트를 라이트와 다크로 그려 `FOLIO_RENDER_DIR`(기본 `.build/renders`)에 PNG로 남긴다.
- 폭과 높이는 `FOLIO_RENDER_SIZES`(`1180,720,1440x900`처럼, 높이를 빼면 페이지 끝까지)로, 화면과 상황은 `FOLIO_RENDER_SCREENS`(이름 앞부분)와 `FOLIO_RENDER_SCENARIOS`로 고른다.
- 상황에는 지어낸 성적, 사람, 졸업 분류가 들어 있어 성적과 졸업 요건 화면도 빈 화면이 아니다. 상황은 고정된 시각을 기준으로 액션을 거쳐 만들어서 실제 시계와 실제 GIST 폴더에 기대지 않고, 창이 화면에 뜨지 않는다. Xcode 캔버스에서는 같은 상황을 `TodayView`의 `#Preview`로 본다.
- 렌더는 리퀴드 글라스 재질(빠른 추가 칸, 툴바, 사이드바), 노트 보기(TextKit의 편집 보기, `WKWebView`의 미리보기), Claude 패널(`WKWebView`), 창 틀, 뷰 안에서 여는 시트(단원 복습 등), PDF 보기를 그리지 못한다.

## 창 스냅숏

- 디버그 빌드(`mise run build-mac`의 `.build/DerivedData/Build/Products/Debug/Folio.app`)를 `FOLIO_GIST`에 `mise run fixture -- <폴더>`로 만든 가짜 폴더, `FOLIO_SNAPSHOT_DIR`에 저장할 폴더를 주고 `open -n --env …`로 열면 실제 창으로 모든 화면을 PNG로 남기고 종료한다.
- 스냅숏의 단계는 주소(`AppLink`), 창이 띄우는 시트(`ItemSheet`), 화면 상태 요청(`ScreenRequest`: 목록 열 펼치기, 빠른 추가에 줄 넣기, 쪽 열의 범위 고르기)으로만 화면을 움직인다. 화면은 `\.screenRequests`로 받은 요청에 답할 뿐 스냅숏인지 모르므로, 화면 파일에 스냅숏 분기(`SnapshotDriver`)를 두지 않는다. `ScreenFitTests`도 같은 요청으로 화면을 연다.
- 모양과 사이드바는 앱 인자 `-appearance dark`, `-sidebarOpen NO`로 고른다.
- 사용자가 Mac을 쓰는 중이면 `open -n -g`로 뒤에서 띄우고, 실제 창을 찍는 순간에만 앞으로 가져온다. 스냅숏 실행은 창을 앞으로 가져오고, Claude 패널을 연 단계에서는 입력 칸이 포커스를 받는다. 그대로 두면 사용자가 다른 앱에 치던 글이 그 칸으로 들어가고 Return이 질문을 보낸다.

| 변수 | 보는 것 |
| --- | --- |
| `FOLIO_SNAPSHOT_WIDTH`, `FOLIO_SNAPSHOT_HEIGHT` | 창의 폭과 높이. 낮은 창에서 시트가 넘기는 모습은 긴 메모로 연 과제 시트 `course-assignment-edit`로 본다 |
| `FOLIO_SNAPSHOT_TABS` | 툴바의 탭. 그 수(예: `4`, `14`)만큼 탭을 열어 둔다 |
| `FOLIO_SNAPSHOT_PANES` | 칸. `2`, `3`은 앞의 두 탭에 렉처와 공부 칸을 더하고, `courses`는 첫 탭에 두 과목을 나란히 둔다 |
| `FOLIO_SNAPSHOT_COLUMN=open` | 접힌 목록 열을 연 모습 |
| `FOLIO_SNAPSHOT_HOLD` | 적은 단계(쉼표로 여러 개)에서 몇 초 머물러, 그 사이 실제 창(유리 포함)을 `screencapture -l`로 찍게 한다. `screen`을 주면 단계마다 `<단계>.ready`를 써서 바깥 스크립트가 유리와 팝오버까지 찍게 한다 |
| `FOLIO_SNAPSHOT_HOLD_SECONDS` | 머무는 시간(기본 6초). 창을 가렸다 돌아오는 것처럼 그 사이에 할 일이 길 때 늘린다 |
| `FOLIO_SNAPSHOT_CLAUDE=1` | Claude 패널. 모든 단계에서 패널을 열고 가장 최근 대화를 보인다(대화 파일은 가짜 폴더의 `.folio/chats`에 넣어 둔다). 끝에 과목 화면을 `link-claude-before`로 남기고(여기서도 머물 수 있다), 글을 치거나 단추를 눌러야 나오는 상태(쓰던 글, 고치는 중, 보낸 맥락, 이름 바꾸기, 고른 글, 제안을 적용하는 중, 접힘)를 `claude-<상태>.png`로 남긴 뒤, 대화의 첫 앱 링크를 눌러 간 곳을 `link-claude`로 남긴다. 창을 뒤에 띄우면 창 그림에 대화가 비어 나오므로 대화만 찍은 `claude-<상태>-web-0.png`도 함께 남긴다. 이 그림은 바탕이 투명해서(패널의 유리가 바탕이다) 다크는 어두운 바탕 위에 올려야 글이 보인다 |
| `FOLIO_SNAPSHOT_QUICK_ADD=1` | 빠른 추가 칸의 여러 줄(긴 줄, 과목을 찾지 못한 줄, 오늘 화면과 과목 화면의 툴바 팝오버, 칩과 달력, 반복의 직접 설정)만 `quick-add-*.png`로 남긴다 |
| `FOLIO_SNAPSHOT_NOTE_LINK=<노트 ID>` | 노트 링크의 클릭. 그 노트를 `link-note-before`로, 미리보기의 첫 앱 링크를 눌러 간 곳을 `link-note`로 남긴다 |
| `FOLIO_SNAPSHOT_OUTLINE=popover` | 목차 칸을 둘 자리가 없는 폭(`FOLIO_SNAPSHOT_WIDTH=1120`)에서 `course-notes`가 목차 팝오버를 연 모습 |
| `FOLIO_PANE_SESSION=<폴더>` | 회차 배치 기억과 PDF 칸의 폭 변화. 회차에 연결된 첫 노트를 열고, 옆 칸에 렉처를 6쪽으로 열고, 새 탭에서 그 노트를 다시 열고, 칸 경계를 끌고, 셋째 칸을 연다. 단계마다 PNG와 칸 주소(`panes.txt`)를 남긴다. `FOLIO_PANE_SESSION_BEFORE=1`은 배치를 기억하기 전, `FOLIO_PLAIN_PDF=1`은 PDFKit의 기본 보기다 |
| `FOLIO_PANE_BUNDLES=<폴더>` | 칸 묶음. 한 탭에 칸 다섯 개를 열어 한쪽 묶음, 양쪽 묶음, 칸 하나인 묶음과 그 목록을 연 모습을 남기고, 칸 셋인 둘째 탭에서 가운데 칸을 손으로 접는다(손으로 접는 단계는 폭 1280) |
| `FOLIO_TAB_DRAG=<폴더>` | 탭 끌기. 탭 넷을 열고 끌기 모델을 직접 움직여 순서 바꾸기, 본문 가장자리의 합칠 자리, 새 창으로 뗄 자리, 합친 탭, 칸 마디를 줄로 끌어낸 모습과 그 결과를 남긴다. 합성한 포인터 사건으로는 `DragGesture`가 불리지 않는다 |
| `FOLIO_TAB_SWITCH=<파일>` | 탭 전환의 지연. 오늘, 계획, 성적, 과목, 노트, PDF 탭을 열고 탭을 차례로 고르며 main thread가 멈춘 가장 긴 시간을 적는다. 화면을 남겨 둔 탭(`kept`)과 버렸다가 다시 만드는 탭(`evicted`)을 따로 잰다 |
| `FOLIO_SNAPSHOT_FIRST_RUN=1` | 첫 실행 화면. 폴더를 연 실행에서는 뜨지 않으므로, 첫 실행 창 크기 그대로 모든 단계와 폴더를 아직 열 수 없는 세 모습(`missing`, `downloading`, `arriving`)을 `first-run-<단계>.png`로 남긴다 |

- `FOLIO_GIST`로 연 앱은 배치 기억을 사용자의 것과 따로 둔다(`PaneMemoryStore.forThisRun`).
- iPad는 시뮬레이터에서 `SIMCTL_CHILD_`를 붙인 같은 변수로 돌리고, 폴더는 앱 컨테이너 안에 둔다. 칸 묶음에서 iPad의 렉처 자리에는 자료 페이지를 연다. 첫 실행은 `SIMCTL_CHILD_FOLIO_FIRST_RUN_STEP=<단계>`로 그 단계에서 열고 시뮬레이터 화면을 찍는다.
- iPhone은 앱 인자 `-FOLIO_SCENARIO busyDay`로 연다. 시뮬레이터 안의 임시 폴더에 그 상황을 만들어 LMS의 예시까지 보인다.
