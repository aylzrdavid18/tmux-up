#!/usr/bin/env bash
# shellcheck shell=bash
# Turns the parsed model into tmux invocations, or prints them for a dry run.

RUN=0

list_layouts() {
  local i
  for i in "${!LAYOUT_NAMES[@]}"; do
    printf '%-16s %s\n' "${LAYOUT_NAMES[$i]}" "${LAYOUT_ROOTS[$i]}"
  done
}

layout_exists() {
  local want=$1 i
  for i in "${!LAYOUT_NAMES[@]}"; do
    if [ "${LAYOUT_NAMES[$i]}" = "$want" ]; then
      return 0
    fi
  done
  return 1
}

layout_root() {
  local want=$1 i
  for i in "${!LAYOUT_NAMES[@]}"; do
    if [ "${LAYOUT_NAMES[$i]}" = "$want" ]; then
      printf '%s\n' "${LAYOUT_ROOTS[$i]}"
      return 0
    fi
  done
  return 1
}

window_indices_for() {
  local want=$1 i
  for i in "${!WINDOW_LAYOUT[@]}"; do
    if [ "${WINDOW_LAYOUT[$i]}" = "$want" ]; then
      printf '%s\n' "$i"
    fi
  done
}

expand_root() {
  case $1 in
    "~") printf '%s' "$HOME" ;;
    "~/"*) printf '%s/%s' "$HOME" "${1#\~/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

session_running() {
  tmux has-session -t "$1" 2>/dev/null
}

emit() {
  local arg
  if [ "$RUN" -eq 1 ]; then
    "$@"
    return $?
  fi
  printf 'tmux'
  for arg in "$@"; do
    printf ' %q' "$arg"
  done
  printf '\n'
}

build_session() {
  local layout=$1 dry=$2
  local root idx name cmd split target first=1 first_name=""

  root=$(expand_root "$(layout_root "$layout")")
  RUN=$((1 - dry))

  while IFS= read -r idx; do
    name=${WINDOW_NAME[$idx]}
    cmd=${WINDOW_CMD[$idx]}
    split=${WINDOW_SPLIT[$idx]}
    if [ "$first" -eq 1 ]; then
      emit tmux new-session -d -s "$layout" -n "$name" -c "$root" || return 1
      first_name=$name
      first=0
    else
      emit tmux new-window -t "$layout:" -n "$name" -c "$root" || return 1
    fi
    target="$layout:$name"
    if [ -n "$cmd" ]; then
      emit tmux send-keys -t "$target" "$cmd" C-m || return 1
    fi
    case $split in
      h) emit tmux split-window -h -t "$target" -c "$root" || return 1 ;;
      v) emit tmux split-window -v -t "$target" -c "$root" || return 1 ;;
    esac
  done < <(window_indices_for "$layout")

  if [ -n "$first_name" ]; then
    emit tmux select-window -t "$layout:$first_name" || return 1
  fi
}
