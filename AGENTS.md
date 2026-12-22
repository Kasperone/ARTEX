# AGENTS.md — ARTEX

Authorized penetration-testing platform. Go backend, Next.js frontend.
This fork is developed with Cursor + Grok Build CLI 2.x only.

## Startup rule (do this first)

Read `.handoff/<current-branch>.md` if present, else `.handoff/main.md`, and
verify it against reality: `git branch --show-current && git status --porcelain
&& git log --oneline -n 3`. If they disagree, git wins — fix the handoff.
Write one with `/handoff`.

## Repo layout

| Path | What |
|---|---|
| `server/` | HTTP API, manager, isolation, exec-priv, update check |
| `agent/` | LLM agent engine: prompts, tools, planner/worker, providers |
| `db/` | PostgreSQL access + migrations |
| `web/` | Next.js UI (`src/`), static export into `server/webui/dist` |
| `scripts/` | `verify.sh` (CI mirror), `test-*.sh`, backup/rotate helpers |
| `deploy/`, `Dockerfile*`, `docker-compose*.yml` | packaging and deployment |
| `sandbox/`, `egress/`, `intercept/`, `traffic/` | isolation and traffic capture |
| `wire/`, `sourceintel/` | raw-HTTP/WAF tooling, source sinks (analysis only) |
| `telemetry/`, `llmrec/`, `llmpolicy/` | opt-in OTel export, LLM recording, provider policy |
| `.agents/skills/` | local dev skills: `/handoff`, `/verify` |

## Build & verify

```bash
go build ./cmd/artex && go vet ./...
mkdir -p /dev/shm/gt && TMPDIR=/dev/shm/gt ./scripts/verify.sh   # full gate
```

`TMPDIR` **must be short**: `sandbox` tests bind a unix socket under it and
`sun_path` is capped at 108 bytes, so a long path fails with
`bind: invalid argument`. Separately, `go test ./server/` needs a disk-backed
`GOTMPDIR` (e.g. `GOTMPDIR="$HOME/scratch/gotmp"`) because the linker runs out
of space on tmpfs — different variable, different problem.

## Fork & security rules

- **We track upstream, but audit before every merge.** `origin` is
  `Kasperone/ARTEX`; `BaaRai/ARTEX` is a read-only `upstream` remote (push URL
  disabled). We take upstream's work — but **never merge it unreviewed**: a
  security fix is a perfect cover for a backdoor, and commit messages are not
  evidence.

  ```bash
  git fetch upstream && git log --oneline main..upstream/main
  git diff --stat main..upstream/main     # size and shape
  ```

  Audit the non-test diff (`git diff main..upstream/main -- '*.go' ':!*_test.go'`)
  for all four, every time:

  1. **New outbound hosts** — operator-configured targets only, never beacons:
     `… | rg '^\+' | rg -o 'https?://[a-zA-Z0-9._-]+' | sort -u`
  2. **New deps** (`go.mod`/`go.sum`, each `h1:` hashed) and **new
     `exec.Command`/`net.Dial`/`os.Getenv`**, `go:linkname`, `unsafe`, `init()`.
  3. **Removed guards** — deleted `refuse`/`deny`/`fail-closed` lines are the
     highest-risk change; confirm each is a refactor, not a weakening. The
     `prove_goal refused` count and `agent/` `fail-closed` sites must not shrink.
  4. **Green first** — `./scripts/verify.sh` passes on the merge branch before
     `main` moves.

  Last audited 2026-12-22 (`9dd02ec6`, 24 commits): no new host, no new dep, no
  new `exec.Command`/`net.Dial`, invariants unchanged (16 `prove_goal refused`,
  21 `fail-closed`). Re-verify on every fetch — this does not carry forward.
  Never push to `upstream`, never PR into it.
- **Never edit `.gitignore`.** It is upstream's. Local-only paths belong in
  `.git/info/exclude` (`.handoff/` already is).
- **Never `git push` without explicit approval** in the same turn. Committing
  locally is fine when asked; pushing is not.
- **Keep local work on feature branches.** `main` carries upstream plus our own
  commits; land work on a branch and merge it deliberately.
- **Never read or copy `keys/secret.key`** (or `keys/jwt.key`). `secret.key`
  decrypts every stored LLM key, MCP env and task credential. If a task seems
  to need it, stop and ask.
- **Backups stay local.** No off-box copies, no rsync, no uploads — `secret.key`
  must exist in exactly one place. VM snapshots are the off-box story.
- Never commit secrets, tokens, `.env`, `config.json`, or `data/`.

## Conventions

- Go: `gofmt` clean, `go vet` clean, table-driven tests, sentinel errors.
- Shell: `shellcheck -S warning` clean. Under `set -o pipefail` never write
  `cmd | grep -q` (SC2337 — the writer's SIGPIPE races the exit status); use
  `[ -n "$(cmd)" ]`. Use `cp -R`, not `cp -r` (SC2336).
- Commit messages: `type(scope): imperative subject`, body explains *why*. Do
  not reformat or "tidy" code you were not asked to change.

## Testing traps

- `packaging requires zip` → `zip` is not installed.
- `./dev.sh` collides with the live `artex.service` on :8787/:8788 — stop the
  service first, or use other ports.
- `./scripts/backup.sh` needs Docker (`docker compose exec postgres`); on the
  native-Postgres install use `scratch/artex-deploy/backup-now.sh` instead.
