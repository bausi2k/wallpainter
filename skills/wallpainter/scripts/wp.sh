#!/bin/sh
# Wallpainter helper. Usage:
#   wp.sh code   [state.js]   print a fresh 4-hex code that is not on the board yet
#   wp.sh append [state.js]   read events from stdin, check them, stamp a UTC ts, append them
#   wp.sh version [skill-dir] compare the installed skill with the newest tag on GitHub (read-only);
#                             prints the update command when a newer one exists, never runs it
#   wp.sh update [skill-dir] [board-dir]  copy the skill's viewer and helper into the project board when
#                             their version differs (default board-dir .wallpainter); never touches state.js
#   wp.sh serve [board-dir]   serve the board on localhost (one server per project, stable port 8766-8799),
#                             print its URL; reuses a running server
#   wp.sh stop [board-dir]    stop that server
# Default state file: .wallpainter/state.js (or state.js next to this script when run from inside .wallpainter).
# `append` writes nothing when the syntax is invalid (checked with node if available)
# or when a new code (c, own, close, qa) is already on the board or repeated in the batch.

cmd=$1
state=${2:-.wallpainter/state.js}

fail() {
  echo "wp.sh: $1" >&2
  exit 1
}

# --- local board server: one per project, remembered in <board-dir>/.server as "<pid> <port>" ---
port_in_use() {
  python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$1))==0 else 1)"
}

server_alive() {
  kill -0 "$1" 2>/dev/null && ps -p "$1" -o command= 2>/dev/null | grep -q 'http.server' && port_in_use "$2"
}

board_dir() {
  d=${1:-.wallpainter}
  [ -d "$d" ] || fail "board folder not found: $d"
  (cd "$d" && pwd)
}

if [ "$cmd" = serve ]; then
  command -v python3 >/dev/null 2>&1 || fail "python3 is needed for serve"
  dir=$(board_dir "$2") || exit 1
  if [ -s "$dir/.server" ]; then
    read -r pid port < "$dir/.server"
    if server_alive "$pid" "$port"; then
      echo "http://localhost:$port/"
      exit 0
    fi
  fi
  port=${WP_PORT_START:-$((8766 + $(printf '%s' "$dir" | cksum | cut -d' ' -f1) % 34))}
  tries=0
  while port_in_use "$port"; do
    port=$((port + 1))
    [ "$port" -gt 8799 ] && port=8766
    tries=$((tries + 1))
    [ "$tries" -ge 34 ] && fail "no free port between 8766 and 8799"
  done
  nohup python3 -m http.server "$port" --bind 127.0.0.1 --directory "$dir" >/dev/null 2>&1 &
  echo "$! $port" > "$dir/.server"
  i=0
  while ! port_in_use "$port"; do
    i=$((i + 1))
    [ "$i" -gt 30 ] && fail "the server did not start"
    sleep 0.1
  done
  echo "http://localhost:$port/"
  exit 0
fi

if [ "$cmd" = stop ]; then
  dir=$(board_dir "$2") || exit 1
  if [ -s "$dir/.server" ]; then
    read -r pid port < "$dir/.server"
    server_alive "$pid" "$port" && kill "$pid" 2>/dev/null
  fi
  : > "$dir/.server"
  echo "stopped"
  exit 0
fi

# The skill folder: the given one, else the first of the usual install locations.
find_skill_dir() {
  skill_dir=$1
  if [ -z "$skill_dir" ]; then
    for d in "$HOME/.claude/skills/wallpainter" "$HOME/.wallpainter" ".agents/skills/wallpainter"; do
      [ -f "$d/SKILL.md" ] && { skill_dir=$d; break; }
    done
  fi
  [ -f "$skill_dir/SKILL.md" ] || fail "skill folder not found, pass it as the second argument"
  installed=$(sed -n 's/^Skill version: \([0-9][0-9.]*\).*/\1/p' "$skill_dir/SKILL.md" | head -1)
  [ -n "$installed" ] || fail "no 'Skill version:' line in $skill_dir/SKILL.md"
}

# Replace a file through a temp file, so a running script is never overwritten in place.
replace_file() {
  cp "$1" "$2.new" && mv "$2.new" "$2"
}

if [ "$cmd" = update ]; then
  find_skill_dir "$2"
  board=${3:-.wallpainter}
  [ -d "$board" ] || fail "board folder not found: $board"
  [ -f "$skill_dir/assets/index.html" ] && [ -f "$skill_dir/scripts/wp.sh" ] || fail "viewer or helper missing in $skill_dir"
  current=$(sed -n 's/.*data-wp-version="\([^"]*\)".*/\1/p' "$board/index.html" 2>/dev/null | head -1)
  if [ "$current" = "$installed" ]; then
    echo "up to date ($installed)"
    exit 0
  fi
  if [ -n "$current" ]; then
    newest=$(printf '%s\n%s\n' "$current" "$installed" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
    [ "$newest" = "$installed" ] || { echo "project copy is newer ($current > $installed), nothing changed"; exit 0; }
  fi
  replace_file "$skill_dir/assets/index.html" "$board/index.html"
  replace_file "$skill_dir/scripts/wp.sh" "$board/wp.sh"
  echo "updated: ${current:-unknown} -> $installed (reload the board tab)"
  exit 0
fi

if [ "$cmd" = version ]; then
  find_skill_dir "$2"
  remote=${WP_REMOTE:-https://github.com/bausi2k/wallpainter.git}
  latest=$(git ls-remote --tags --refs "$remote" 'v*' 2>/dev/null | sed 's#.*refs/tags/v##' |
    sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
  echo "installed: $installed ($skill_dir)"
  if [ -z "$latest" ]; then
    echo "latest: unknown (GitHub not reachable)"
    exit 0
  fi
  echo "latest: $latest"
  newest=$(printf '%s\n%s\n' "$installed" "$latest" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
  if [ "$installed" = "$latest" ] || [ "$newest" = "$installed" ]; then
    echo "up to date"
  else
    echo "update available"
    echo "update (run it yourself, then type /wallpainter): D=\"$skill_dir\"; U=https://raw.githubusercontent.com/bausi2k/wallpainter/v$latest/skills/wallpainter; for f in SKILL.md references/commands.md scripts/wp.sh assets/index.html; do mkdir -p \"\$D/\$(dirname \$f)\" && curl -fsSL \"\$U/\$f\" -o \"\$D/\$f\"; done"
  fi
  exit 0
fi

[ -f "$state" ] || fail "state file not found: $state"

# node from PATH, a common install location, or the newest nvm version (nvm is often a shell function)
find_node() {
  command -v node 2>/dev/null && return
  for n in /opt/homebrew/bin/node /usr/local/bin/node "$HOME"/.nvm/versions/node/*/bin/node; do
    [ -x "$n" ] && last=$n
  done
  [ -n "$last" ] && printf '%s\n' "$last"
}

# 4-hex code from the system random source; never digits only, so it cannot look like a number
new_code() {
  while :; do
    c=$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')
    case $c in *[a-f]*) ;; *) continue ;; esac
    grep -q "\"$c\"" "$state" || { printf '%s\n' "$c"; return; }
  done
}

# values of c, own, close, qa (any content, same lines as codes_of) that are not exactly 4 lowercase hex characters
shape_errors() {
  grep -v -E '"?t"?: ?"(answer|patch)"' "$1" |
    grep -o -E '(^|[^A-Za-z0-9_])"?(c|own|close|qa)"?: ?"[^"]*"' |
    sed -E 's/.*: ?"([^"]*)"$/\1/' |
    grep -v -E '^[0-9a-f]{4}$'
}

# new codes of a batch: values of c, own, close, qa in every line that is not an answer or patch event
codes_of() {
  grep -v -E '"?t"?: ?"(answer|patch)"' "$1" |
    grep -o -E '(^|[^A-Za-z0-9_])"?(c|own|close|qa)"?: ?"[0-9a-f]{4}"' |
    grep -o -E '"[0-9a-f]{4}"' | tr -d '"'
}

case $cmd in
  code)
    new_code
    ;;
  append)
    dir=$(mktemp -d) || fail "cannot create a temporary directory"
    trap 'rm -rf "$dir"' EXIT
    cat > "$dir/new.js"
    [ -s "$dir/new.js" ] || fail "no events on stdin"

    bad=$(shape_errors "$dir/new.js" | head -1)
    [ -z "$bad" ] || fail "\"$bad\" is not a valid code: use exactly 4 lowercase hex characters from 'wp.sh code'"

    codes_of "$dir/new.js" | sort > "$dir/codes.txt"
    dup=$(uniq -d "$dir/codes.txt" | head -1)
    [ -z "$dup" ] || fail "code \"$dup\" is used more than once in this batch"
    while read -r c; do
      [ -n "$c" ] || continue
      grep -q "\"$c\"" "$state" && fail "code \"$c\" is already on the board"
    done < "$dir/codes.txt"

    node_bin=$(find_node)
    if [ -n "$node_bin" ]; then
      { echo 'function W(){}'; cat "$dir/new.js"; } > "$dir/check.js"
      "$node_bin" --check "$dir/check.js" 2> "$dir/err.txt" || {
        sed -n '1,6p' "$dir/err.txt" >&2
        fail "syntax error, nothing written"
      }
    else
      echo "wp.sh: node not found, syntax not checked" >&2
    fi

    # stamp events that carry no ts yet, so the viewer can show when each one happened
    now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    sed "/[{,] *\"\{0,1\}ts\"\{0,1\}:/!s/^W({/W({\"ts\":\"$now\",/" "$dir/new.js" >> "$state"
    printf 'ok: %s events appended\n' "$(grep -c '^W(' "$dir/new.js")"
    ;;
  *)
    fail "usage: wp.sh code|append [state.js] | version [skill-dir] | update [skill-dir] [board-dir] | serve|stop [board-dir]"
    ;;
esac
