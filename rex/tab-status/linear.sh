#!/bin/bash
# Linear issues for the Rex panel, through Linear's official GraphQL API with
# your personal API keys, one per Linear workspace.
#
#   linear.sh set-key        ask for a key (hidden), check it, save it in the
#                            macOS Keychain under its workspace; run once per workspace
#   linear.sh list           the saved workspaces and their team keys
#   linear.sh forget-key [WORKSPACE]   delete one workspace's key, or all
#   linear.sh issue KEY      print the cached issue (e.g. ABC-123) as JSON; fetch
#                            it in the background when the cache is old, or
#                            right away with TAB_STATUS_FORCE=1
#
# Each key is a Keychain item, service "tab-status-linear", account = the
# workspace's URL key. Which workspace an issue is in comes from its team key
# (the ABC of ABC-123): set-key records each workspace's teams in
# ~/.local/state/tab-status/linear-workspaces.json (no secrets; outside the
# dotfiles repo on purpose). An unknown team key makes it re-read the teams.
# LINEAR_API_KEY in the environment is tried last, for any team.
#
# A key is never printed, logged or put on a command line: curl reads it from
# stdin, and the Keychain gets it through `security -i`.

SERVICE=tab-status-linear
OLD_SERVICE=rex-limits-linear   # keys saved before the rename to tab-status
API=https://api.linear.app/graphql
cache=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status/linear
state=${XDG_STATE_HOME:-$HOME/.local/state}/tab-status
map="$state/linear-workspaces.json"
FRESH=600   # seconds an issue stays fresh
RETRY=120   # seconds between attempts after a failure

key_of() { # WORKSPACE -> key on stdout
  security find-generic-password -s "$SERVICE" -a "$1" -w 2>/dev/null ||
    security find-generic-password -s "$OLD_SERVICE" -a "$1" -w 2>/dev/null
}

# gql KEY BODY_JSON: POST to Linear, print the response.
gql() {
  [ -n "$1" ] || return 1
  printf 'Authorization: %s\nContent-Type: application/json\n' "$1" |
    curl -sS -m 8 --fail -H @- --data-binary "$2" "$API"
}

WHO='{"query":"{ viewer { name } organization { urlKey name } teams(first: 250) { nodes { key } } }"}'

# Record (or update) one workspace and its teams in the map.
remember() { # INFO_JSON (response of WHO)
  mkdir -p "$state"
  local tmp; tmp=$(mktemp "$state/.map.XXXXXX") || return 1
  jq -c --argjson r "$1" '
    ($r.data.organization.urlKey) as $ws
    | {workspaces: ((.workspaces // [] | map(select(.url_key != $ws)))
        + [{url_key: $ws, name: $r.data.organization.name, teams: [$r.data.teams.nodes[].key]}])}
  ' "$map" 2>/dev/null >"$tmp" ||
    jq -cn --argjson r "$1" '{workspaces: [{url_key: $r.data.organization.urlKey,
      name: $r.data.organization.name, teams: [$r.data.teams.nodes[].key]}]}' >"$tmp"
  mv "$tmp" "$map"
}

workspaces() { jq -r '.workspaces[]?.url_key' "$map" 2>/dev/null; }

# Re-read every saved workspace's teams (a team was added or renamed).
refresh_teams() {
  local ws r
  for ws in $(workspaces); do
    r=$(gql "$(key_of "$ws")" "$WHO") || continue
    printf '%s' "$r" | jq -e '.data.organization.urlKey' >/dev/null 2>&1 && remember "$r"
  done
}

# The workspace whose teams include TEAM, or nothing.
workspace_for() {
  jq -r --arg t "$1" 'first(.workspaces[]? | select(.teams | index($t)) | .url_key) // empty' "$map" 2>/dev/null
}

set_key() {
  echo "Linear personal API key for the Rex panel. Run this once per Linear workspace."
  echo "Create one in Linear: Settings → Security & access → Personal API keys."
  echo
  local k r ws name
  IFS= read -rsp "Key (hidden): " k; echo
  k=$(printf '%s' "$k" | tr -d '[:space:]')
  if ! printf '%s' "$k" | grep -Eq '^[A-Za-z0-9_]{20,}$'; then
    echo "That doesn't look like a Linear API key. Nothing saved."; return 1
  fi
  r=$(gql "$k" "$WHO")
  ws=$(printf '%s' "$r" | jq -r '.data.organization.urlKey // empty' 2>/dev/null)
  if [ -z "$ws" ] || ! printf '%s' "$ws" | grep -Eq '^[A-Za-z0-9_-]+$'; then
    echo "Linear refused the key (or is unreachable). Nothing saved."; return 1
  fi
  printf 'add-generic-password -U -a "%s" -s "%s" -l "Rex panel: Linear API key (%s)" -w "%s"\n' \
    "$ws" "$SERVICE" "$ws" "$k" | security -i >/dev/null 2>&1 || { echo "Keychain refused to save it."; return 1; }
  remember "$r"
  rm -rf "$cache"
  name=$(printf '%s' "$r" | jq -r '"\(.data.viewer.name) in \(.data.organization.name) (teams: \([.data.teams.nodes[].key] | join(", ")))"')
  echo "Saved for $name."
  echo "Another workspace? Run Linear: Set API Key again with its key."
}

list() {
  [ -r "$map" ] || { echo "No Linear workspaces saved."; return; }
  jq -r '.workspaces[] | "\(.url_key)  \(.name)  teams: \(.teams | join(", "))"' "$map"
}

forget_key() {
  local ws
  for ws in ${1:-$(workspaces)}; do
    security delete-generic-password -s "$SERVICE" -a "$ws" >/dev/null 2>&1 && echo "Removed the key for $ws."
    security delete-generic-password -s "$OLD_SERVICE" -a "$ws" >/dev/null 2>&1
    [ -r "$map" ] && jq -c --arg w "$ws" '.workspaces |= map(select(.url_key != $w))' "$map" >"$map.tmp" && mv "$map.tmp" "$map"
  done
  rm -rf "$cache"
}

# The keys to try for TEAM: its workspace's, else every saved one, then LINEAR_API_KEY.
keys_for() {
  local ws; ws=$(workspace_for "$1")
  if [ -z "$ws" ] && [ -r "$map" ]; then
    # Unknown team: re-read the teams, at most once per RETRY.
    local stamp="$state/.teams-read" now; now=$(date +%s)
    if [ $((now - $(cat "$stamp" 2>/dev/null || echo 0))) -ge $RETRY ]; then
      echo "$now" >"$stamp"; refresh_teams; ws=$(workspace_for "$1")
    fi
  fi
  if [ -n "$ws" ]; then echo "$ws"; else workspaces; fi
  [ -n "$LINEAR_API_KEY" ] && echo "@env"
}

fetch() { # ISSUE -> writes $cache/ISSUE.json
  local id=$1 f="$cache/$1.json" now body resp issue ws k why=nokey
  now=$(date +%s)
  mkdir -p "$cache"
  body=$(jq -cn --arg id "$id" \
    '{query: "query($id: String!) { issue(id: $id) { identifier title url state { name type } } }", variables: {id: $id}}')
  for ws in $(keys_for "${id%-*}"); do
    if [ "$ws" = "@env" ]; then k=$LINEAR_API_KEY; else k=$(key_of "$ws"); fi
    [ -n "$k" ] || continue
    if resp=$(gql "$k" "$body"); then
      issue=$(printf '%s' "$resp" | jq -c '.data.issue // empty' 2>/dev/null)
      [ -n "$issue" ] && break
      why=notfound
    else
      [ "$why" = notfound ] || why=error
    fi
  done
  local tmp; tmp=$(mktemp "$cache/.$id.XXXXXX") || return
  if [ -n "$issue" ]; then
    jq -cn --argjson i "$issue" --argjson t "$now" '{issue: $i, fetched_at: $t, tried_at: $t}' >"$tmp"
  else
    # Keep what we had: the panel shows it as old instead of an error.
    local old; old=$(jq -c '.issue // null' "$f" 2>/dev/null); [ -n "$old" ] || old=null
    local at; at=$(jq -r '.fetched_at // 0' "$f" 2>/dev/null); [ -n "$at" ] || at=0
    jq -cn --argjson i "$old" --argjson a "$at" --argjson t "$now" --arg e "$why" \
      '{issue: $i, fetched_at: $a, tried_at: $t, error: $e}' >"$tmp"
  fi
  mv "$tmp" "$f"
}

issue() {
  local id=$1 f="$cache/$1.json" now fetched tried
  printf '%s' "$id" | grep -Eq '^[A-Z][A-Z0-9]{0,9}-[0-9]+$' || return 1
  now=$(date +%s)
  fetched=$(jq -r '.fetched_at // 0' "$f" 2>/dev/null || echo 0); fetched=${fetched:-0}
  tried=$(jq -r '.tried_at // 0' "$f" 2>/dev/null || echo 0); tried=${tried:-0}
  if [ -n "$TAB_STATUS_FORCE" ]; then
    fetch "$id"   # the panel's r key: fetch now and wait for it
  elif [ $((now - fetched)) -ge $FRESH ] && [ $((now - tried)) -ge $RETRY ]; then
    if [ -r "$f" ]; then (fetch "$id" &) >/dev/null 2>&1; else fetch "$id"; fi
  fi
  cat "$f" 2>/dev/null
}

case "$1" in
  set-key) set_key; s=$?; read -rsn1 -p "Press any key to close."; echo; exit $s ;;
  list) list ;;
  forget-key) forget_key "$2" ;;
  issue) issue "$2" ;;
  *) echo "usage: linear.sh set-key | list | forget-key [WORKSPACE] | issue KEY" >&2; exit 2 ;;
esac
