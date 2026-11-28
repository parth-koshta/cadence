#!/usr/bin/env bash
# Updates Cadence to its newest release, then rebuilds and reinstalls it. Your habits file is never touched.
#   ./update.sh               show what's new, ask, then update, rebuild and reopen Cadence
#   ./update.sh --check       only show what's new
#   ./update.sh --yes         don't ask
#   ./update.sh --no-install  update the code and build, but don't install (passed on to build.sh)
# A release is a tag vX.Y.Z on GitHub's main (README, "Releasing"). Until the project has one, this follows main.
# It only ever fast-forwards: a copy with changes of its own is left alone.
set -euo pipefail
cd "$(dirname "$0")"
export GIT_TERMINAL_PROMPT=0

CHECK=0 YES=0 BUILD_ARGS=()
for arg in "$@"; do
  case "$arg" in
    --check) CHECK=1 ;;
    --yes|-y) YES=1 ;;
    --no-install) BUILD_ARGS+=(--no-install) ;;
    *) echo "Unknown option: $arg (try --check, --yes or --no-install)"; exit 2 ;;
  esac
done

finish() {   # keep the Terminal window readable when Cadence opened it
  local code=$?
  if [[ -t 0 && -n "${TERM_PROGRAM:-}" && $CHECK == 0 && -z "${CADENCE_NO_PAUSE:-}" ]]; then
    echo; read -r -p "Press Return to close." _ || true
  fi
  exit $code
}
trap finish EXIT

version() {  # v0.2.0, "v0.2.0 + 3 changes", or the commit when there's no release
  local d; d=$(git describe --tags --long --match 'v[0-9]*.[0-9]*.[0-9]*' "${1:-HEAD}" 2>/dev/null || true)
  if [[ $d =~ ^(v[0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)-g[0-9a-f]+$ ]]; then
    local n=${BASH_REMATCH[2]}
    if [[ $n == 0 ]]; then echo "${BASH_REMATCH[1]}"; elif [[ $n == 1 ]]; then echo "${BASH_REMATCH[1]} + 1 change"; else echo "${BASH_REMATCH[1]} + $n changes"; fi
  else git rev-parse --short "${1:-HEAD}"; fi
}

if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != true ]]; then
  echo "This folder isn't a git checkout of Cadence, so it can't update itself. Get it again with git clone (README)."
  exit 1
fi
UPSTREAM=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)
[[ -z $UPSTREAM ]] && git rev-parse --verify --quiet origin/main >/dev/null && UPSTREAM=origin/main
if [[ -z $UPSTREAM ]]; then echo "This copy isn't connected to GitHub (no origin/main), so there's nothing to update from."; exit 1; fi

echo "→ Asking GitHub for the newest release…"
if ! git fetch --quiet --tags --force; then echo "Couldn't reach GitHub, so nothing changed."; exit 1; fi

# The newest release on main; a project with no releases yet follows main itself.
NAME=$(git tag --list 'v*' --merged "$UPSTREAM" | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -t. -k1.2,1n -k2,2n -k3,3n | tail -1 || true)
if [[ -n $NAME ]]; then TARGET=$(git rev-parse "$NAME^{commit}"); else TARGET=$(git rev-parse "$UPSTREAM"); NAME=""; fi
HEAD=$(git rev-parse HEAD)

if git merge-base --is-ancestor "$TARGET" "$HEAD"; then
  echo "✓ Cadence is up to date ($(version))."
  exit 0
fi
if ! git merge-base --is-ancestor "$HEAD" "$TARGET"; then
  echo "This copy has changes of its own that aren't on $UPSTREAM, so it can't update by fast-forward. Nothing changed."
  echo "Keep your changes on a branch, then run ./update.sh again. (Cadence never merges.)"
  exit 1
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "Some of Cadence's files here were edited and not committed, so nothing changed:"
  git status --short --untracked-files=no | sed 's/^/  /'
  echo "Commit or undo those edits, then run ./update.sh again."
  exit 1
fi

COUNT=$(git rev-list --count "$HEAD..$TARGET")
LABEL=${NAME:-$(git rev-parse --short "$TARGET")}
echo "Cadence $LABEL: $COUNT new change$([[ $COUNT == 1 ]] || echo s) ($(version) → $LABEL)"
git log --format='  • %s' "$HEAD..$TARGET" | head -40
(( COUNT > 40 )) && echo "  … and $((COUNT - 40)) more"

if [[ $CHECK == 1 ]]; then echo "To install it: ./update.sh"; exit 0; fi
if [[ $YES == 0 ]]; then
  if [[ ! -t 0 ]]; then echo "Nothing changed. To install it without being asked: ./update.sh --yes"; exit 3; fi
  read -r -p "Install it? Your habits aren't touched. [y/N] " answer
  [[ $answer =~ ^[Yy] ]] || { echo "Nothing changed."; exit 0; }
fi

git merge --ff-only --quiet "$TARGET"
if ! ./build.sh "${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"}"; then
  echo "✗ The new version didn't build, so Cadence stays on $(version "$HEAD"), the version you had."
  git reset --quiet --keep "$HEAD"
  exit 1
fi
echo "✓ Cadence is now $(version). Your habits weren't touched."
