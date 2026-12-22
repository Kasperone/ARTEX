#!/usr/bin/env bash
# preCompact hook: warn that the context window is about to be compacted and
# point at /handoff, so the state that matters is written down before the
# conversation is summarised and detail is lost.
#
# Contract (Cursor hooks.json, preCompact entry):
#   - stdin: JSON describing the event (ignored here)
#   - stdout: one JSON object; a `user_message` string is shown to the user
#   - exit 0: never block compaction. This is advisory only.
#
# Grok Build reads Cursor-native entries under `preCompact` only while
# [features] cursor_hook_entries is on; the hook is inert (and harmless) when
# that is off.
set -euo pipefail

# Drain stdin so the parent never blocks writing the event payload.
cat >/dev/null 2>&1 || true

# Branch name, so the warning can name the exact handoff file to write.
# Falls back to "main" outside a git checkout or on a detached HEAD.
branch="$(git branch --show-current 2>/dev/null || true)"
[ -n "$branch" ] || branch="main"
slug="${branch//\//-}"

printf '{"user_message": "%s"}\n' \
  "Context is near compaction — detail will be lost when the conversation is summarised. Run /handoff now to write .handoff/${slug}.md, then start a fresh session to continue. See AGENTS.md for the startup rule."

exit 0
