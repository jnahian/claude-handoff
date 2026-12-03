#!/bin/bash
# Shared helpers for the handoff plugin. Sourced by every script.

HANDOFF_HOME="${HANDOFF_HOME:-$HOME/.claude/handoff}"
STATE_DIR="$HANDOFF_HOME/state"
PENDING_DIR="$HANDOFF_HOME/pending"

# Defaults, the same as userConfig in plugin.json.
THRESHOLD_TOKENS=390000            # context tokens at or above which a handoff is requested
PENDING_TTL_MIN=120                # a written handoff is offered to new sessions for this long
AUTO_LAUNCH=1                      # 1 = open a new iTerm2 tab after writing the handoff
DOCS_DIR="$HOME/.claude/handoffs"  # documents go in $DOCS_DIR/<project>/

# The plugin's settings. Claude Code exports the ones the user set to hooks as
# CLAUDE_PLUGIN_OPTION_*; the skill's scripts get no such variables, so they set
# them before sourcing this file, from arguments the skill fills in from
# ${user_config.*}. A value that is empty or malformed keeps the default.
case "$CLAUDE_PLUGIN_OPTION_THRESHOLD_TOKENS" in
  ''|*[!0-9]*) ;;
  *) THRESHOLD_TOKENS=$CLAUDE_PLUGIN_OPTION_THRESHOLD_TOKENS ;;
esac
case "$CLAUDE_PLUGIN_OPTION_PENDING_TTL_MIN" in
  ''|*[!0-9]*) ;;
  *) PENDING_TTL_MIN=$CLAUDE_PLUGIN_OPTION_PENDING_TTL_MIN ;;
esac
case "$CLAUDE_PLUGIN_OPTION_AUTO_LAUNCH" in
  true|1) AUTO_LAUNCH=1 ;;
  false|0) AUTO_LAUNCH=0 ;;
esac
case "$CLAUDE_PLUGIN_OPTION_DOCS_DIR" in
  '~'|'~/'*) DOCS_DIR="$HOME${CLAUDE_PLUGIN_OPTION_DOCS_DIR#\~}" ;;
  /*) DOCS_DIR=$CLAUDE_PLUGIN_OPTION_DOCS_DIR ;;
esac

mkdir -p "$STATE_DIR" "$PENDING_DIR"

# Git toplevel if inside a repo, otherwise the physical directory.
project_root() {
  local d="${1:-$PWD}"
  git -C "$d" rev-parse --show-toplevel 2>/dev/null && return
  (cd "$d" 2>/dev/null && pwd -P) || printf '%s\n' "$d"
}

# Stable filename-safe key for a project root.
project_key() {
  printf '%s' "$1" | cksum | awk '{print $1 "-" $2}'
}

safe_id() {
  printf '%s' "$1" | tr -cd 'A-Za-z0-9_-'
}

# Age of a file in minutes. GNU stat first: on Linux the BSD form prints junk.
file_age_min() {
  local m
  m=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0)
  echo $(( ($(date +%s) - m) / 60 ))
}

# True if an unconsumed, unexpired handoff exists for this project key.
pending_fresh() {
  local f="$PENDING_DIR/$1"
  [ -f "$f" ] && [ "$(file_age_min "$f")" -lt "$PENDING_TTL_MIN" ]
}
