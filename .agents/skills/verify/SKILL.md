---
name: verify
description: >-
  Run the repo's full verification suite (./scripts/verify.sh with a short
  TMPDIR) plus shellcheck on every modified .sh file, then report a concise
  pass/fail summary. Use when the user runs /verify, or asks to "run the tests",
  "verify the build", "check everything", or "is this green".
disable-model-invocation: true
---

# Verify

Run the whole gate and report it in a few lines. This runs only when you type
`/verify` — the model cannot trigger it.

## Steps

1. **Confirm where you are.** `git rev-parse --show-toplevel` — every command
   below runs from the repo root, not a subdirectory.

2. **Run the full suite with a SHORT TMPDIR.** Both parts matter:

   ```bash
   mkdir -p /dev/shm/gt && TMPDIR=/dev/shm/gt ./scripts/verify.sh
   ```

   - `TMPDIR` **must** be short: the `sandbox` tests bind a unix socket under
     `$TMPDIR`, and the kernel's `sun_path` limit is 108 bytes. A long path
     (e.g. `$HOME/scratch/gotmp`) fails every case with
     `bind: invalid argument`. `/dev/shm/gt` is tmpfs and short — use it.
   - Do not add `GOTMPDIR` here. That is for `go test ./server/` on its own,
     where the linker needs disk, not for `verify.sh`.

   This takes several minutes. Let it finish; do not truncate it with `head`.

3. **Shellcheck every modified `.sh` file.** Collect them, tracked and
   untracked, including the new-file case:

   ```bash
   { git diff --name-only HEAD -- '*.sh'; git ls-files --others --exclude-standard -- '*.sh'; } \
     | sort -u | xargs -r shellcheck -S warning
   ```

   `-S warning` matches the repo's CI gate. A clean run prints nothing and
   exits 0. Also cover the repo's own hook scripts if you touched them:

   ```bash
   shellcheck -S warning .cursor/hooks/*.sh
   ```

4. **Report** — this exact shape, nothing longer:

   ```
   verify.sh        PASS  (or FAIL: <step name>)
   shellcheck       PASS  (N files)  (or FAIL: <file>:<line> SC####)
   ```

   Then, only if something failed, the first failing step's output (up to ~20
   lines) and the one-line cause. Do not summarise a passing run step by step.

## Reading a failure

- A `sandbox` failure with `bind: invalid argument` is the TMPDIR path length,
  not a real regression — re-run with `TMPDIR=/dev/shm/gt`.
- `build packaging tests` failing on `packaging requires zip` means `zip` is
  missing from the machine, not that the build broke.
- `shellcheck` findings on lines you did not touch were probably already there:
  check with `git stash` before assuming your change caused them.

## What this does not cover

`verify.sh --security` (govulncheck) is a separate, slower gate. Run it only
when the user asks for a security pass.
