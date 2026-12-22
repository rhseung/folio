# MCP와 Claude 패널

`folio mcp`와 앱의 Claude 패널을 고칠 때 읽는다. 사용법은 `folio help mcp`와 스킬(`.claude/skills/folio/SKILL.md`)에 있다.

## 도구

- `folio mcp`는 모든 쓰기 액션과 읽기 명령을 표준 입출력 MCP 도구로 연다. 도구 결과의 JSON은 한 줄로 줄이고 null, 빈 배열, 빈 객체를 뺀다.
- 도구 정의는 질문마다 함께 가므로 `--propose`에는 과목 대화에 쓰는 도구만 연다(액션과 읽기 선언은 `panel: true`, 손 읽기 명령은 `HandRead.panel`). 나머지에는 범용 도구 두 개(`ToolCatalog.general`)로 닿는다. `action_search`는 `folio help <하고 싶은 일>`과 같은 순위(`CommandFinder`, FolioIndex)로 명령과 입력 형식(JSON Schema)을 찾고, `action_run`은 명령 이름과 JSON 입력으로 그 명령의 도구를 그대로 부른다. 그래서 `--propose`의 쓰기는 제안이 되고, 성적 잠금은 명령 자신이 지킨다. 터미널의 `folio mcp`에도 같은 두 도구가 있다.
- 손 명령 `add`(빠른 추가 한 줄)는 MCP에서 쓰기 도구로 연다(`MCPServer.builds`).
- GIST 폴더를 읽지 못하면 빈 목록이 아니라 오류로 답한다(`ReadContext.courses`, `Resolver.courses`). 권한이 없으면 folio mcp를 띄운 앱을 다시 열라고 알린다. CLI가 업데이트되면 실행 중이던 `folio mcp`의 실행 파일이 지워지고, macOS가 그 프로세스의 iCloud 폴더 접근을 거부할 수 있기 때문이다.

## 제안 단계

- 앱의 Claude 패널은 쓰기를 제안으로만 받는다(`docs/axes.md` "제안"). 앱이 도구를 직접 돌린다(`PanelTools`, #477). iPad와 iPhone은 하위 프로세스를 띄울 수 없기 때문이다. 연결은 Anthropic API 키 하나이고, Claude Code를 띄우던 경로(`CLIProvider`, 구독 설정)는 지웠다. `folio mcp --propose`는 바깥 클라이언트가 같은 제안 단계를 쓰도록 남아 있다.
- 두 경로는 같은 선언에서 같은 도구를 만든다. 도구 목록과 입력 스키마(`ToolCatalog`), 이름으로 항목 찾기(`Resolver`), 제안 사본(`ProposalStage`)은 `FolioActions`에 있고, `folio mcp`는 그 위에 MCP 형식과 명령줄 실행만 얹는다.
- `PanelTools`는 읽기 선언과 액션만 돌리므로 패널에 여는 손 읽기 명령은 읽기 선언으로 둔다(`material read`, `note images`, `note format`, `search`). FolioActions가 직접 못 쓰는 것은 부르는 쪽이 넣는다. 검색 색인은 `ActionContext.searches`, `action_search`의 순위는 `PanelTools`의 `finds`다. 그림은 결과의 `PictureReading`으로 넘기고, 패널은 이미지 블록, 명령줄은 `--out` 폴더의 파일, MCP는 image content로 준다. 그려 보기(`note figure render`, `note widget render`)는 아직 명령줄에만 있다(#477).
- 제안 단계는 한 답(`--propose`는 질문마다 새 프로세스, `PanelTools`는 답마다 새 값)의 제안을 GIST 폴더의 임시 사본(`StagedFolder`, APFS 복제)에 차례로 실제로 실행해 쌓는다(`ProposalStage`). 다음 쓰기의 미리 실행과 읽기가 그 사본에서 돌아서, `unit add` 뒤의 `unit pages add`, `note add` 뒤의 `note edit`이 제안 단계에서 통과하고, 읽은 결과의 그 항목에는 `proposed`가 붙는다. 사본에 없는 이 기기의 색인을 읽는 `search`는 `LocalIndexRead`로 뺀다.
- 사본 안에서는 `CoordinatedFile`이 사본 밖으로 가는 쓰기를 막는다.
- 폴더만으로는 실패하는 제안은 기대는 앞 제안의 번호(`ActionProposal.after`)를 지닌다. 패널은 그 제안이 적용되기 전에는 따로 적용하지 않고(`ChatMessage.waiting`), 모두 적용은 같은 사본 검사(`Workspace.stagedRefusal`)로 차례대로 확인한다.
- 지난 답이 낸 제안의 상태(적용, 거절, 실패, 대체됨)는 그 답의 글에 붙이지 않고 다음 사용자 차례의 `<proposal_states>` 블록으로 보낸다(`ClaudeClient.history`). assistant 차례에 `명령 {JSON}: 상태` 줄이 있으면 모델이 그 모양을 따라 도구를 부르지 않고 같은 줄을 답에 글로 쓴다.
- 패널의 제안 카드는 그림을 노트에서처럼 지금 모양(라이트나 다크)으로 보인다.
- 문제집을 만드는 제안(`booklet make`, `problem collect`)은 승인해도 패널이 액션을 그대로 돌리지 않는다. 앱은 액션 안에서 그림을 그리지 못하므로(`docs/axes.md`의 그림 스타일), 승인한 뒤 화면 밖에서 그림을 그리고 빌드해(`Workspace.prebuilt`) 그 PDF를 받은 액션을 제안의 ID와 함께 실행한다. 몇 초가 걸리는 동안 그 제안과 그 뒤에서 차례를 기다리는 제안은 단추 대신 "적용하는 중"을 보이고(`ClaudeModel.applying`), 다시 적용하거나 거절할 수 없다. 그리지 못한 그림은 빼고 만들고 어느 문제인지 알린다.
    - 제안 단계의 CLI는 그리는 함수(`drawsFigure`)를 가지므로 사본에서 그려 만들어 본다. `PanelTools`는 앱의 main actor 밖에서 돌아 그리지 못하므로 미리 실행만 한다.
    - 모두 적용의 사본 검사(`Workspace.stagedRefusal`)는 문제집을 만드는 제안을 dry run으로만 본다. 사본에서 실제로 만들면 컴파일이 main actor를 막는다. 그래서 만든 문제집에 기대는 뒤의 제안은 모두 적용으로 한 번에 적용하지 못하고, 문제집을 적용한 뒤에 적용한다.

## 작업별 모델

- Claude를 부르는 작업(`ClaudeTask`)마다 모델과 effort를 `settings.json`의 `models`에 둔다. 기본값은 `TaskModel.defaults(for:)` 한 곳에 있고, 파일에 없는 작업은 기본값으로 읽는다. 출력 길이(`max_tokens`)는 작업이 정하므로 표에 두지 않는다(`TaskConfig`).
- 모델 메뉴의 항목은 Models API(`GET /v1/models`)가 준 모델이다(`ModelInfo`, `Workspace.loadModels`). 앱에 모델 목록을 따로 두지 않는다. Folio의 요청은 adaptive thinking과 effort로 생각의 깊이를 정하므로 둘을 모두 받는 모델만 새 것부터 보이고(`ModelInfo.menu`), 이름은 API의 `display_name`에서 "Claude "를 뗀 것이다. 목록은 실행마다 한 번, 키가 바뀌면 다시 읽는다.
- 앱은 모델 ID를 적어 두지 않고 대신 고르지도 않는다. 사용자가 모델 탭 맨 위에서 기본 모델(`settings.json`의 `defaultModel`)을 고르면 모든 작업이 그 모델을 쓰고, 작업 줄에서 다른 모델을 고르면 그 작업만 바뀐다(`models.<작업>.model`, 없으면 기본 모델을 따른다: `Settings.modelID(for:)`). 작업 줄에서 기본 모델과 같은 모델을 고르면 그 작업의 고르기를 지운다. 작업마다의 effort 기본값은 코드에 둔다(`TaskModel.defaults`).
- 모델이 없는 작업은 요청을 만들기 전에 `ClaudeError.noModel`로 멈추고, 모델 탭에서 기본 모델을 고르라고 알린다. 패널은 입력 칸을 막고 같은 안내를 보이되, 입력 칸의 모델 메뉴에서 그 대화의 모델을 고르면 바로 쓸 수 있다.
- 목록을 읽기 전이거나 읽지 못했으면 사용자가 이미 고른 모델만 보인다(`Settings.modelChoices`). 이때 이름은 ID에서 읽는다(`ModelName`). 작업 표에 있는데 목록에 없는 모델도 고른 값이 사라지지 않게 메뉴 끝에 남긴다.
- 모델이 받지 않는 effort 단계는 메뉴에서 누르지 못한다. 모델을 바꿔 고른 단계가 없어지면 그 아래에서 가장 가까운 단계로 옮기고, 대화마다 모델만 바꾼 경우에는 요청을 만들 때 같은 규칙으로 바꾼다(`ModelInfo.effort(nearest:)`).
- 설정 탭은 `folio://settings/model`이다. 옛 이름 `claude`로 연 링크도 이 탭을 연다.

## 답의 토큰 상한

- 앱은 모델의 이름과 값을 따로 적어 두지 않는다. Messages API는 토큰만 알려 주므로 답의 상한도 토큰으로 센다. 금액은 사용량 화면이 관리자 키로 Usage and Cost API에서 읽을 때만 보인다(#477).
- 답은 요청이 끝날 때마다 그때까지 쓴 토큰(`StreamEvent.spent`)을 알리고, 패널의 상태 줄이 상한과 함께 고리로 보인다. 세는 토큰은 캐시에서 읽은 입력을 뺀 것(`Usage.freshTokens`)이다. 도구 반복은 요청마다 앞의 대화를 다시 보내고 그 대부분이 캐시에서 읽히므로, 그것까지 세면 도구를 몇 번만 불러도 상한에 닿는다.
- 상한은 `settings.json`의 `answerCapTenThousandTokens`(만 단위, 기본 50만 토큰)다.
- 상한은 다음 요청을 보내기 전에만 본다(`AnswerBudget`). 넘었으면 답을 멈춘 채 패널이 더 쓸지 묻고, 더 쓰면 상한이 같은 폭만큼 오른다. 멈추면 마지막 요청이 부른 도구는 돌리지 않고 그때까지의 글과 제안으로 답을 끝낸다(`MessagesResponse.capped`). 이미 보낸 요청은 되돌릴 수 없어서 상한을 조금 넘을 수 있다.
- 돈의 한도는 Anthropic 콘솔의 지출 한도다. 닿으면 API가 `enforced_spend_limit_reached`로 거절하고(`ClaudeError.spendLimit`), 다시 보내도 같으므로 기다리지 않고 패널에 콘솔에서 한도를 올리라고 알린다.

## 사용량과 관리자 키

- 키 칸은 둘이다. API 키(`APIKeyStore`)는 Claude를 부르고, 선택으로 넣는 관리자 키(`AdminKeyStore`, `sk-ant-admin…`)는 사용량을 읽는다. 관리자 키는 Claude를 부를 수 없어서 API 키 칸에 넣으면 저장하지 않고 알린다.
- 두 키는 iCloud 키체인으로만 기기 사이를 옮겨 간다. 키체인 동기화가 켜졌는지는 앱이 알 수 없으므로, API 키를 넣은 기기가 `settings.json`에 `keyConnected`를 남긴다. 이 값은 참인데 키가 없는 기기의 키 칸과 Claude 패널은 이 기기에서 키를 넣으라고 알린다.
- 모델 탭의 사용량 영역(`UsagePanel`, `UsageModel`)은 한 기간(이번 달, 지난달, 30일)의 `UsageSummary`를 그린다. 관리자 키가 있으면 Usage and Cost Analytics API(`AdminAPI`, beta `analytics-usage-cost-2026-08-24`)에서 읽은 금액(센트)으로, 없거나 읽지 못하면 이 기기들의 기록(`api_usage` 줄)에서 센 토큰으로 만든다. 두 경우의 모양이 같아 화면은 단위만 보고 그린다.
- 금액은 Folio의 키가 쓴 것만 센다. 키 목록의 힌트 끝 네 글자가 API 키와 같은 키를 찾아 `api_key_ids[]`로 거르고, 조직 전체와의 몫을 함께 보인다. 하나로 정해지지 않으면 조직 전체를 보이고 그렇다고 알린다.
- Anthropic은 하루를 UTC로 나누고 몇 시간 늦게 집계한다. 응답의 `data_refreshed_at`보다 뒤에 끝나는 날은 값이 모자랄 수 있어 도표에서 흐리게 그린다.
- 작업별 토큰은 Anthropic이 작업을 모르므로 늘 기기의 기록에서 센다. 남은 크레딧과 콘솔의 지출 한도는 콘솔 조직이 읽을 API가 없어 보이지 않는다.

## 자료 읽기(#85)

- `material read`(PDF의 쪽 글과 쪽 그림), `recording transcript`(받아쓰기), `note images`(노트의 그림)는 패널과 터미널의 `folio mcp`가 함께 쓰고, 그림은 MCP image content로 준다. 터미널에서는 `--out <폴더>`(GIST 폴더 밖)에 쓴다. 읽기 선언이고 아무것도 쓰지 않는다.
- 한 번에 주는 양은 `ReadingLimit`이 정하고, 넘으면 잘라서 다음 범위를 알려 준다.
- 파일은 조정된 읽기(`CoordinatedFile.read`)로 읽으므로 아직 iCloud에 있는 파일은 먼저 내려받는다. 받지 못해 읽기가 실패하면 `StorageError.away`가 되고, 도구 결과에 그 이유(`ErrorReason.inCloud`)가 간다. `note images`는 읽지 못한 그림마다 `problem`에 이유를 적고 나머지는 준다.
- 쪽 글의 규칙(그림 자리 문자 U+FFFC 빼기, 첫 네 줄 중 가장 큰 글자를 제목으로)은 `PageText` 하나이고, PDFKit 읽기와 그림 줄이기는 `FolioStorage`의 `PDFPages`다.
