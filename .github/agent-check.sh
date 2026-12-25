#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$repo_root"

case "${#}:${1:-}" in
  1:test) ;;
  *)
    echo "usage: agent-check.sh test" >&2
    exit 64
    ;;
esac

for cmd in uv flock; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "agent-check.sh: missing required command: $cmd" >&2
    exit 127
  fi
done

if [ -n "${XDG_CACHE_HOME:-}" ]; then
  lock_dir="$XDG_CACHE_HOME/agent-check-locks/agent-avatar-generator"
elif [ -n "${HOME:-}" ]; then
  lock_dir="$HOME/.cache/agent-check-locks/agent-avatar-generator"
else
  lock_dir="${TMPDIR:-/tmp}/agent-check-locks-agent-avatar-generator-$(id -u)"
fi
mkdir -p "$lock_dir" || exit 126
[ -d "$lock_dir" ] && [ ! -L "$lock_dir" ] || exit 126
chmod 700 "$lock_dir" || exit 126
if command -v sha256sum >/dev/null 2>&1; then
  lock_key="$(printf '%s\n' "$repo_root" | sha256sum | awk '{print $1}')" || exit 126
else
  lock_key="$(printf '%s\n' "$repo_root" | cksum | awk '{print $1 "-" $2}')" || exit 126
fi
lock_path="$lock_dir/$lock_key.lock"
[ -n "$lock_path" ] && [ ! -L "$lock_path" ] || exit 126
exec 9>>"$lock_path" || exit 126
flock 9 || exit 126

uv sync --locked --all-extras --no-build --no-install-project 9>&- || exit 126
PYTHONPATH="$repo_root/src" OPENAI_API_KEY="" uv run --no-sync pytest -v 9>&-
PYTHONPATH="$repo_root/src" uv run --no-sync python -m agent_avatar_generator manifest 9>&-
PYTHONPATH="$repo_root/src" uv run --no-sync python -m agent_avatar_generator generate --preset qa-reviewer --dry-run 9>&-
