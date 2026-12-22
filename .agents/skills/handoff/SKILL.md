---
name: handoff
description: >-
  Write or update the session handoff file for the current git branch at
  .handoff/<branch>.md, using a fixed five-section template. Use when the user
  runs /handoff, asks to "hand off", "save state", "write a handoff", or before
  ending a long session. Never writes secrets.
disable-model-invocation: true
---

# Session handoff

Capture the state a *fresh* session needs to continue this work, in one small
file. This runs only when you type `/handoff` — the model cannot trigger it.

## Steps

1. **Find the branch.** Run `git branch --show-current`. Replace every `/` with
   `-` to get the slug: `fix/privacy-and-shell-hygiene` → `fix-privacy-and-shell-hygiene`.
   If it prints nothing (detached HEAD), use `git rev-parse --short HEAD`.

   ```bash
   branch="$(git branch --show-current)"
   [ -n "$branch" ] || branch="$(git rev-parse --short HEAD)"
   slug="${branch//\//-}"
   ```

2. **Find the main checkout.** `--git-common-dir` may print a *relative* path
   (`.git`, or `../.git` from a subdirectory), so resolve it to absolute before
   taking the parent — otherwise you write to the wrong place:

   ```bash
   gitdir="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
   main="$(dirname "$gitdir")"
   ```

   `$main` is the main checkout even when this session runs in a linked
   worktree. The handoff file lives there:

   ```
   "$main"/.handoff/<slug>.md
   ```

   Write there, never into the worktree, so every worktree of this repo shares
   one handoff per branch. Create `.handoff/` if it does not exist.

3. **Gather the facts.** Do not recall them — read them:
   ```bash
   git branch --show-current
   git status --porcelain
   git log --oneline -n 10
   git log --oneline main..HEAD        # commits on this branch only
   ```

4. **Write the file** with exactly this structure. Replace the bracketed parts;
   delete a line rather than leaving a placeholder.

```markdown
# Handoff — <branch>

Updated <YYYY-MM-DD HH:MM UTC>. <N> commits ahead of `main`.

## Goal

<One or two sentences: what this branch is trying to achieve.>

## Current State & Commits

- Working tree: <clean | N modified, M untracked — name them>
- <hash> <subject>
- <hash> <subject>

## Key Decisions

- <Decision and the reason. Only things a newcomer would otherwise re-litigate.>

## Blockers / Caveats

- <Known trap, environmental quirk, or unverified assumption.>

## Exact Next Step

<The single next action, specific enough to run or start immediately.>
```

5. **Overwrite, do not append.** The file is the current state, not a log; git
   history already holds the past. If a previous handoff exists, keep any
   still-true caveats and drop the stale ones.

6. **Report** the path you wrote and its line count. Do not paste the body back.

## Hard rule: no secrets

**Never write** an API key, token, password, cookie, JWT, private key, or the
contents of `keys/secret.key`, `keys/jwt.key`, `config.json`, or any `.env` into
a handoff. Not even a prefix, a hash, or "the key starting with sk-".

If the state genuinely depends on a credential, write **where it lives and how
to obtain it** instead:

```markdown
- Needs a valid ARTEX session token: sign in at http://127.0.0.1:8787.
- DB password: in the local `config.json` (gitignored). Do not copy it here.
```

`.handoff/` is gitignored through `.git/info/exclude`, but treat it as
world-readable anyway — it is a plain file on disk.
