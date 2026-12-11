#!/usr/bin/env bash
# fetch_jri_templates.sh — JRI 공통 표준 양식/지침 바이너리를 Google Drive에서 일괄 다운로드
#
# 받는 파일들은 hwp/hwpx/pdf/xlsx 등 0.5MB 안팎의 바이너리라 인라인 복사 불가.
# 내부 Drive fileId 는 공개 저장소에 두지 않는다. 받을 목록(매니페스트)은 저장소 밖
# 설정 파일에서 읽고, 이 스크립트로 로컬 templates/common/ 캐시에 받음.
# 받은 파일은 init_project.sh가 신규 과제 폴더로 자동 배치.
#
# 사전조건:
#   pip install gdown   (또는 pipx install gdown)
#   - 매니페스트 파일 (기본 ~/.config/ji-project-template/jri-templates.tsv,
#     환경변수 JRI_TEMPLATES_MANIFEST 로 바꿀 수 있음)
#     형식: 한 줄에 "<fileId><TAB><subdir><TAB><파일명>", '#' 로 시작하는 줄은 주석
#     예시: templates/jri-templates.tsv.example. fileId 는 원내 공유 자료에서 받는다.
#   - 사용자 Drive 계정에서 해당 fileId에 접근 권한이 있어야 함
#   - 권한 거부되면 처음 한 번 브라우저 인증이 필요할 수 있음
#
# 사용법:
#   scripts/fetch_jri_templates.sh [target_dir]
#     target_dir 기본값: <repo>/templates/common/
#
# 동작:
#   - 이미 받은 파일은 건너뜀 (덮어쓰기 없음)
#   - 실패한 파일은 경고만 남기고 계속 진행

set -euo pipefail

if ! command -v gdown >/dev/null 2>&1; then
  echo "ERROR: gdown 미설치. 다음 중 하나로 설치:" >&2
  echo "  pip install gdown" >&2
  echo "  pipx install gdown" >&2
  echo "  brew install gdown   # (homebrew 패키지 있을 경우)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TARGET="${1:-$REPO_ROOT/templates/common}"

mkdir -p "$TARGET/research-design"
mkdir -p "$TARGET/report"

FAILED=0

fetch() {
  local id="$1"
  local subdir="$2"
  local name="$3"
  local dest="$TARGET/$subdir/$name"

  if [[ -f "$dest" ]]; then
    echo "  skip: $subdir/$name (이미 존재)"
    return 0
  fi

  echo "  fetch: $subdir/$name"
  if gdown --quiet --fuzzy "https://drive.google.com/uc?id=$id" -O "$dest" 2>/dev/null; then
    return 0
  fi

  rm -f "$dest"
  echo "    WARN: 다운로드 실패 (권한 확인 필요). fileId=$id" >&2
  FAILED=$((FAILED + 1))
  return 0
}

MANIFEST="${JRI_TEMPLATES_MANIFEST:-$HOME/.config/ji-project-template/jri-templates.tsv}"
if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: 매니페스트 없음: $MANIFEST" >&2
  echo "  templates/jri-templates.tsv.example 을 복사해 fileId 를 채운 뒤 다시 실행:" >&2
  echo "  mkdir -p ~/.config/ji-project-template" >&2
  echo "  cp \"$REPO_ROOT/templates/jri-templates.tsv.example\" ~/.config/ji-project-template/jri-templates.tsv" >&2
  exit 1
fi

echo "Target: $TARGET"
echo "Manifest: $MANIFEST"
echo ""
while IFS=$'\t' read -r id subdir name || [[ -n "${id:-}" ]]; do
  [[ -z "${id// }" || "$id" == \#* ]] && continue
  if [[ -z "${subdir:-}" || -z "${name:-}" || "$id" == "<DRIVE_FILE_ID>" ]]; then
    echo "  WARN: 건너뜀 (fileId 미입력 또는 형식 오류): ${name:-$id}" >&2
    continue
  fi
  if [[ "$name" == */* ]]; then
    echo "  WARN: 파일명에 '/' 가 있어 건너뜀: $name" >&2
    continue
  fi
  case "$subdir" in
    research-design|report) ;;
    *) echo "  WARN: 알 수 없는 subdir '$subdir' — 건너뜀" >&2; continue ;;
  esac
  fetch "$id" "$subdir" "$name" </dev/null
done < "$MANIFEST"

echo ""
if [[ $FAILED -gt 0 ]]; then
  echo "완료 (실패 $FAILED건). 실패 항목은 Drive에서 수동으로 받아 적절한 위치에 배치."
  echo "받을 목록은 매니페스트($MANIFEST) 참고."
else
  echo "완료. 모든 파일 다운로드 성공."
fi
