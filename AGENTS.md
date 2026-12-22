# AGENTS.md — ARTEX

Authorized penetration-testing platform. Go backend, Next.js frontend.
This fork is developed with Cursor + Grok Build CLI 2.x only.

## Startup rule (do this first)

Read `.handoff/<current-branch>.md` if it exists, else `.handoff/main.md`.
Verify it against reality before trusting it:

```bash
git branch --show-current && git status --porcelain && git log --oneline -n 3
```

If the handoff disagrees with git, the handoff is stale — trust git, and fix
the handoff. To write one, run `/handoff`.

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
| `telemetry/`, `llmrec/`, `llmpolicy/` | opt-in OTel export, LLM recording, provider policy |
| `skills/` | shipped agent skills |
| `.agents/skills/` | local dev skills for this fork: `/handoff`, `/verify` |

## Build & verify

```bash
go build ./cmd/artex                      # backend
go vet ./...                              # before committing Go

# full gate — CI mirror, several minutes
mkdir -p /dev/shm/gt && TMPDIR=/dev/shm/gt ./scripts/verify.sh
```

`TMPDIR` **must be short**. The `sandbox` tests bind a unix socket under
`$TMPDIR` and the kernel's `sun_path` limit is 108 bytes; a long path fails
every case with `bind: invalid argument`. `/dev/shm/gt` is short and tmpfs.

For `go test ./server/` alone, the linker also needs disk — use a disk-backed
`GOTMPDIR` outside tmpfs, e.g. `GOTMPDIR="$HOME/scratch/gotmp"`. Do not confuse
the two: `GOTMPDIR` is about build output, `TMPDIR` here is about the socket path.

## Fork & security rules

- **This fork is independent of upstream.** `origin` is `Kasperone/ARTEX`. The
  original `BaaRai/ARTEX` is kept as a read-only `upstream` remote for review
  only — never push to it, never PR into it. To take a change from there:

  ```bash
  git fetch upstream
  git log --oneline main..upstream/main    # what they have that we don't
  git cherry-pick <sha>                    # take only what we want
  ```

  Review the diff before cherry-picking; we decide case by case what enters
  our version.
- **Never edit `.gitignore`.** It is upstream's. Local-only paths belong in
  `.git/info/exclude` (`.handoff/` already is).
- **Never `git push` without explicit approval** in the same turn. Committing
  locally is fine when asked; pushing is not.
- **Keep local work on feature branches.** Leave `main` matching upstream.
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
- Commit messages: `type(scope): imperative subject`, body explains *why*.
- Do not reformat or "tidy" code you were not asked to change.

## Testing traps

- `sandbox` `bind: invalid argument` → TMPDIR too long (see above).
- `build packaging tests` failing on `packaging requires zip` → `zip` missing.
- `./dev.sh` collides with the live `artex.service` on :8787/:8788. Stop the
  service first, or run on other ports.
- `./scripts/backup.sh` does not work on a native-Postgres install (it shells
  out to `docker compose exec postgres`).
