#!/bin/bash

historydir=${CFAST_CI_STATE_DIR:-$HOME/.cfastbot}/history
history_limit=180
body_only=

while getopts 'b' option; do
  case $option in
    b) body_only=1 ;;
    *) exit 2 ;;
  esac
done
shift "$((OPTIND - 1))"
if [ "$#" -ne 0 ]; then
  printf 'Usage: %s [-b]\n' "${0##*/}" >&2
  exit 2
fi

if [ ! -d "$historydir" ]; then
  printf 'History directory not found: %s\n' "$historydir" >&2
  exit 1
fi

repo=${CFAST_REPO:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)} || exit 1

format_status() {
  local file=$1 revision message icon revision_info
  revision=${file##*/}
  revision=${revision%.txt}
  message=$(head -n 1 -- "$file") || return 1
  message=${message%$'\r'}

  case $message in
    'Build success!'*) icon=:green_circle: ;;
    'Build failure'*) icon=:red_circle: ;;
    *' has warnings.') icon=:purple_circle: ;;
    *) return 1 ;;
  esac

  if [[ ! "$revision" =~ ^[0-9a-fA-F]{4,40}$ ]]; then
    printf 'Invalid CFAST revision hash in history file: %s\n' "$file" >&2
    return 2
  fi

  if ! revision_info=$(git -C "$repo" log -1 --format='%H%n%cd' --date=local "$revision^{commit}" --) ||
     [[ "$revision_info" != *$'\n'?* ]]; then
    printf 'Could not read the commit date for CFAST revision %s in %s (history file: %s)\n' \
      "$revision" "$repo" "$file" >&2
    return 2
  fi

  printf '%s **%s**\n\n' "$icon" "$message"
  printf -- '- [CFAST Revision: %s](https://github.com/firemodels/cfast/commit/%s)\n' \
    "$revision" "${revision_info%%$'\n'*}"
  printf -- '- CFAST Revision date: %s\n\n' "${revision_info#*$'\n'}"
}

shopt -s nullglob
files=("$historydir"/*.txt)
history=()
if [ "${#files[@]}" -gt 0 ]; then
  while IFS= read -r file; do
    case ${file##*/} in
      *_errors.txt|*_warnings.txt) continue ;;
    esac
    if entry=$(format_status "$file"); then
      history+=("$entry")
      if [ "${#history[@]}" -ge "$history_limit" ]; then
        break
      fi
    elif [ "$?" -eq 2 ]; then
      exit 1
    fi
  done < <(ls -1t -- "${files[@]}")
fi

if [ "${#history[@]}" -eq 0 ]; then
  printf 'No Cfastbot build statuses found in %s\n' "$historydir" >&2
  exit 1
fi

if [ -z "$body_only" ]; then
  printf '### Status - %s\n\n' "$(date)"
  printf '%s\n\n' "${history[0]}"
  printf '### Status History\n\n'
fi
printf '%s\n\n' "${history[@]}"
