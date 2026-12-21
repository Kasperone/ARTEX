#!/usr/bin/env bash
# Tests for docker_repo_uses_distro_suite in install.sh: the check that drops a
# Docker apt repo left behind by get.docker.com on a derivative such as Kali.
#
# get.docker.com keys its repo URL off /etc/os-release ID + codename, so on Kali it
# writes "Suites: kali-rolling" against download.docker.com/linux/debian and every
# apt update then fails. install.sh removes that file, and must remove ONLY that
# file: an unrelated line mentioning the distro name (a comment, a second entry)
# must not condemn a valid repo.
#
# The function is sourced from install.sh and driven over fixture files, so no
# apt, sudo or network is touched.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

extract_check(){
  sed -n '/^docker_repo_uses_distro_suite(){/,/^}/p' "$1"
}

check_fn="$(extract_check install.sh)"
if [ -z "$check_fn" ]; then
  echo "FAIL: docker_repo_uses_distro_suite not found in install.sh" >&2
  exit 1
fi
# shellcheck disable=SC2086
eval "$check_fn"

pass=0 fail=0
ok_case(){ pass=$((pass+1)); printf '  ok   %s\n' "$1"; }
bad_case(){ fail=$((fail+1)); printf '  FAIL %s\n' "$1"; }

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

# write <name> <content> — fixture file in the scratch dir, path echoed back.
write(){
  local path="$dir/$1"
  printf '%s' "$2" > "$path"
  printf '%s' "$path"
}

deb822_suites(){ # URI + Suites + optional trailing lines
  printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: stable\n%s' "$1" "$2" "${3:-}"
}

# expect <want: delete|keep> <file> <distro> <label>
expect(){
  local want="$1" file="$2" distro="$3" label="$4" got
  if docker_repo_uses_distro_suite "$file" "$distro"; then got=delete; else got=keep; fi
  if [ "$got" = "$want" ]; then ok_case "$label"; else bad_case "$label (want $want, got $got)"; fi
}

# --- the damage this exists to undo ------------------------------------------
expect delete "$(write broken.sources "$(deb822_suites https://download.docker.com/linux/debian kali-rolling)")" \
  kali "deb822 kali-rolling repo on kali is removed"

expect delete "$(write broken.list 'deb https://download.docker.com/linux/debian kali-rolling stable
')" kali "one-line kali-rolling repo on kali is removed"

# --- valid repos that must survive -------------------------------------------
expect keep "$(write ok-bookworm.sources "$(deb822_suites https://download.docker.com/linux/debian bookworm)")" \
  debian "valid bookworm repo on debian is kept"

expect keep "$(write ok-debian.list 'deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian bookworm stable
')" debian "one-line bookworm repo on debian is kept"

# The regression: a comment mentioning the distro must not condemn the repo.
expect keep "$(write comment.sources "$(deb822_suites https://download.docker.com/linux/debian bookworm '# added for ubuntu hosts
')")" ubuntu "valid repo with a comment naming the distro is kept"

# The same, for a distro whose name appears in an unrelated second entry.
expect keep "$(write second-entry.sources "$(deb822_suites https://download.docker.com/linux/debian bookworm 'Types: deb
URIs: https://example.invalid/ubuntu
Suites: ubuntu
')")" ubuntu "unrelated ubuntu entry does not condemn the docker repo"

# Stanzas are independent: a valid Docker bookworm stanza followed by an unrelated
# stanza whose suite names the distro must still be kept (the check reads the
# Suites of the Docker stanza only, not every suite in the file).
expect keep "$(write two-stanza.sources "$(deb822_suites https://download.docker.com/linux/debian bookworm '
Types: deb
URIs: https://example.invalid/repo
Suites: ubuntu
')")" ubuntu "suites from another stanza do not condemn the docker repo"

# A repo for a different vendor is never touched, whatever the distro.
expect keep "$(write other.list 'deb https://deb.debian.org/debian bookworm main
')" kali "non-docker repo is ignored"

# An empty distro id disables the check rather than matching everything.
expect keep "$(write broken2.sources "$(deb822_suites https://download.docker.com/linux/debian kali-rolling)")" \
  "" "empty distro id never matches"

# A missing file is not an error.
if docker_repo_uses_distro_suite "$dir/does-not-exist" kali; then
  bad_case "missing file reported as broken"
else
  ok_case "missing file is ignored"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
