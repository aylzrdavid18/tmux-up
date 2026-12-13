#!/usr/bin/env bash
# shellcheck shell=bash
# Reader for the small YAML subset used by layouts.yaml.
# Supported: two-space nesting, "key: value" scalars, "- name: value" items,
# full-line comments and trailing " #" comments.

LAYOUT_NAMES=()
LAYOUT_ROOTS=()
WINDOW_LAYOUT=()
WINDOW_NAME=()
WINDOW_CMD=()
WINDOW_SPLIT=()
PARSE_ERRORS=()
DEFAULT_SHELL="/bin/bash"
DEFAULT_HISTORY="10000"

trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

unquote() {
  local s=$1
  case $s in
    \"*\") s=${s#\"}; s=${s%\"} ;;
    \'*\') s=${s#\'}; s=${s%\'} ;;
  esac
  printf '%s' "$s"
}

reset_model() {
  LAYOUT_NAMES=()
  LAYOUT_ROOTS=()
  WINDOW_LAYOUT=()
  WINDOW_NAME=()
  WINDOW_CMD=()
  WINDOW_SPLIT=()
  PARSE_ERRORS=()
  DEFAULT_SHELL="/bin/bash"
  DEFAULT_HISTORY="10000"
}

valid_name() {
  case $1 in
    ""|*[!a-z0-9_-]*) return 1 ;;
    [a-z]*) return 0 ;;
    *) return 1 ;;
  esac
}

validate_model() {
  local i layout
  if [ "${#LAYOUT_NAMES[@]}" -eq 0 ]; then
    PARSE_ERRORS+=("no layouts defined")
  fi
  for i in "${!LAYOUT_NAMES[@]}"; do
    if [ -z "${LAYOUT_ROOTS[$i]}" ]; then
      PARSE_ERRORS+=("layout ${LAYOUT_NAMES[$i]} has no root")
    fi
  done
  for i in "${!WINDOW_NAME[@]}"; do
    layout=${WINDOW_LAYOUT[$i]}
    if [ -z "${WINDOW_NAME[$i]}" ]; then
      PARSE_ERRORS+=("layout $layout has a window without a name")
    fi
    case ${WINDOW_SPLIT[$i]} in
      ""|h|v) ;;
      *) PARSE_ERRORS+=("layout $layout window ${WINDOW_NAME[$i]}: split must be h or v") ;;
    esac
  done
  [ "${#PARSE_ERRORS[@]}" -eq 0 ]
}

parse_config() {
  local file=$1
  local lineno=0 section="" layout="" idx=-1
  local raw line indent stripped key value

  reset_model
  if [ ! -r "$file" ]; then
    PARSE_ERRORS+=("cannot read $file")
    return 1
  fi

  while IFS= read -r raw || [ -n "$raw" ]; do
    lineno=$((lineno + 1))
    line=$raw
    case $line in
      *" #"*) line=${line%% #*} ;;
    esac
    stripped=${line#"${line%%[! ]*}"}
    indent=$(( ${#line} - ${#stripped} ))
    line=$(trim "$stripped")
    [ -z "$line" ] && continue
    case $line in
      \#*) continue ;;
    esac

    if [ "$indent" -eq 0 ]; then
      case $line in
        defaults:) section="defaults" ;;
        layouts:) section="layouts" ;;
        *) PARSE_ERRORS+=("line $lineno: expected defaults: or layouts:") ;;
      esac
      layout=""
      continue
    fi

    if [ "$section" = "defaults" ]; then
      key=$(trim "${line%%:*}")
      value=$(unquote "$(trim "${line#*:}")")
      case $key in
        shell) DEFAULT_SHELL=$value ;;
        history_limit) DEFAULT_HISTORY=$value ;;
        *) PARSE_ERRORS+=("line $lineno: unknown default $key") ;;
      esac
      continue
    fi

    if [ "$section" != "layouts" ]; then
      PARSE_ERRORS+=("line $lineno: content outside a section")
      continue
    fi

    if [ "$indent" -eq 2 ]; then
      layout=$(trim "${line%%:*}")
      if valid_name "$layout"; then
        LAYOUT_NAMES+=("$layout")
        LAYOUT_ROOTS+=("")
      else
        PARSE_ERRORS+=("line $lineno: bad layout name '$layout'")
        layout=""
      fi
      continue
    fi

    if [ -z "$layout" ]; then
      PARSE_ERRORS+=("line $lineno: window data before a layout name")
      continue
    fi

    if [ "$indent" -eq 4 ]; then
      key=$(trim "${line%%:*}")
      value=$(unquote "$(trim "${line#*:}")")
      case $key in
        root) LAYOUT_ROOTS[$(( ${#LAYOUT_NAMES[@]} - 1 ))]=$value ;;
        windows) : ;;
        *) PARSE_ERRORS+=("line $lineno: unknown layout key $key") ;;
      esac
      continue
    fi

    if [ "$indent" -eq 6 ]; then
      case $line in
        "- name:"*)
          idx=$((idx + 1))
          WINDOW_LAYOUT+=("$layout")
          WINDOW_NAME+=("$(unquote "$(trim "${line#- name:}")")")
          WINDOW_CMD+=("")
          WINDOW_SPLIT+=("")
          ;;
        *) PARSE_ERRORS+=("line $lineno: expected '- name:'") ;;
      esac
      continue
    fi

    if [ "$indent" -ge 8 ]; then
      if [ "$idx" -lt 0 ]; then
        PARSE_ERRORS+=("line $lineno: window field without a window")
        continue
      fi
      key=$(trim "${line%%:*}")
      value=$(unquote "$(trim "${line#*:}")")
      case $key in
        cmd) WINDOW_CMD[$idx]=$value ;;
        split) WINDOW_SPLIT[$idx]=$value ;;
        *) PARSE_ERRORS+=("line $lineno: unknown window key $key") ;;
      esac
      continue
    fi
  done < "$file"

  validate_model
}
