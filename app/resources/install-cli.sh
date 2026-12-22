#!/bin/bash
# Folio 앱 번들에 든 CLI 압축본을 ~/.local/lib/folio에 풀고 ~/.local/bin/folio 링크를 만든다. 첫 실행 설정과 설정의 정보
# 묶음이 보이는 명령이 이것을 부르고, CLI가 앱과 버전이 다를 때도 이것을 부른다(`CLIUpdate`).
#
# 앱이 직접 풀지 않고 셸이 푸는 이유: 샌드박스 앱이 쓴 파일에는 격리 표시(com.apple.quarantine)가 붙고, 격리된 ad-hoc 서명
# CLI는 실행하자마자 SIGKILL로 죽는다. 셸은 샌드박스 밖이라 표시가 붙지 않으므로 Developer ID 서명과 공증 없이 실행된다.
#
# 표준 출력에는 쓰지 않는다. `folio mcp`처럼 표준 출력이 프로토콜인 명령이 실행되다가 이 스크립트를 부를 수 있다.
set -euo pipefail

app=$(cd "$(dirname "$0")/../.." && pwd)
zip="$app/Contents/Resources/folio-cli.zip"
lib="$HOME/.local/lib/folio"
bin="$HOME/.local/bin"
quiet=false
if [ "${1:-}" = --quiet ]; then quiet=true; fi

if [ ! -f "$zip" ]; then
  echo "error: $app has no CLI (folio-cli.zip)" >&2
  exit 1
fi

# 바꿀 폴더와 같은 볼륨에 풀어야 아래의 mv가 복사 없는 이름 바꾸기가 된다.
mkdir -p "$HOME/.local"
tmp=$(mktemp -d "$HOME/.local/folio-cli.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$zip" "$tmp"
# 압축본에 격리 표시가 있으면 ditto가 풀린 파일에도 옮긴다. 그대로 두면 위와 같은 이유로 CLI가 죽는다.
xattr -dr com.apple.quarantine "$tmp" 2>/dev/null || true
# 실행 파일만 옮기면 문자열 카탈로그 번들을 찾지 못해 죽으므로 폴더째 바꾼다. 같은 볼륨 안의 이름 바꾸기라 실행 중인 CLI도
# 끝까지 옛 파일을 읽는다.
mkdir -p "$bin"
rm -rf "$lib.old"
if [ -e "$lib" ]; then mv "$lib" "$lib.old"; fi
mkdir -p "$(dirname "$lib")"
mv "$tmp/folio" "$lib"
rm -rf "$lib.old"
ln -sf "$lib/folio" "$bin/folio"

completions="$HOME/.local/share/zsh/site-functions"
mkdir -p "$completions"
FOLIO_CLI_UPDATED=1 "$lib/folio" completion zsh >"$completions/_folio" 2>/dev/null || true

# 샌드박스 앱은 ~/.local을 읽지 못한다. 앱이 읽을 수 있는 자기 Application Scripts 폴더에 설치한 버전을 남겨, 설정이 설치
# 상태를 보이게 한다.
id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
version=$(FOLIO_CLI_UPDATED=1 "$lib/folio" --version)
scripts="$HOME/Library/Application Scripts/$id"
if mkdir -p "$scripts" 2>/dev/null; then printf '%s\n' "$version" >"$scripts/cli-version" || true; fi

if [ "$quiet" = false ]; then
  echo "installed folio $version at $bin/folio" >&2
  case ":$PATH:" in
    *":$bin:"*) ;;
    *) echo "add $bin to PATH: echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc" >&2 ;;
  esac
fi
