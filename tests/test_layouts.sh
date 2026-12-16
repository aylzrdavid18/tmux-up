#!/usr/bin/env bash
# shellcheck shell=bash
# Plain bash checks for the parser and the command builder.
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib/parse.sh
. "$ROOT/lib/parse.sh"
# shellcheck source=../lib/session.sh
. "$ROOT/lib/session.sh"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

CASES=0
FAILURES=0

ok() {
  CASES=$((CASES + 1))
  printf 'ok   %s\n' "$1"
}

bad() {
  CASES=$((CASES + 1))
  FAILURES=$((FAILURES + 1))
  printf 'FAIL %s: %s\n' "$1" "$2"
}

check_eq() {
  local label=$1 want=$2 got=$3
  if [ "$want" = "$got" ]; then
    ok "$label"
  else
    bad "$label" "want [$want] got [$got]"
  fi
}

sample="$TMP/layouts.yaml"
cat >"$sample" <<'YAML'
defaults:
  shell: /bin/bash
  history_limit: 5000

layouts:
  cron:
    root: ~/ops
    windows:
      - name: jobs
        cmd: crontab -l
      - name: logs
        cmd: tail -f /var/log/cron
        split: h
  deploy:
    root: /srv/deploy
    windows:
      - name: run
        split: v
YAML

parse_config "$sample"
check_eq "config parses" "0" "$?"
check_eq "layout count" "2" "${#LAYOUT_NAMES[@]}"
check_eq "first layout" "cron" "${LAYOUT_NAMES[0]}"
check_eq "window count" "3" "${#WINDOW_NAME[@]}"
check_eq "split recorded" "h" "${WINDOW_SPLIT[1]}"
check_eq "default history" "5000" "$DEFAULT_HISTORY"
check_eq "layout exists" "0" "$(layout_exists cron; echo $?)"
check_eq "layout missing" "1" "$(layout_exists nightly; echo $?)"
check_eq "root expanded" "$HOME/ops" "$(expand_root "$(layout_root cron)")"
check_eq "cron window count" "2" "$(window_indices_for cron | wc -l | tr -d ' ')"

dry=$(build_session cron 1)
case $dry in
  *"new-session -d -s cron -n jobs"*) ok "dry run starts a session" ;;
  *) bad "dry run starts a session" "$dry" ;;
esac
case $dry in
  *"send-keys -t cron:jobs"*) ok "dry run sends the command" ;;
  *) bad "dry run sends the command" "$dry" ;;
esac
case $dry in
  *"split-window -h -t cron:logs"*) ok "dry run honours split" ;;
  *) bad "dry run honours split" "$dry" ;;
esac

if valid_name "Bad Name"; then
  bad "bad layout name rejected" "accepted"
else
  ok "bad layout name rejected"
fi

cat >"$TMP/broken.yaml" <<'YAML'
layouts:
  cron:
    root: /tmp
    windows:
      - name: one
        split: diagonal
YAML
if parse_config "$TMP/broken.yaml"; then
  bad "broken config rejected" "parse returned success"
else
  ok "broken config rejected"
fi
check_eq "error count" "1" "${#PARSE_ERRORS[@]}"

printf '\n%s checks, %s failures\n' "$CASES" "$FAILURES"
[ "$FAILURES" -eq 0 ]
