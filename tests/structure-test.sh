#!/bin/zsh
# Structure checks for the Wallpainter repository. Usage: tests/structure-test.sh [repo-root]
# The expected version is read from SKILL.md, so a version bump needs no edit here.
HERE=${0:A:h}
cd "${1:-$HERE/..}" || exit 1

SKILL=skills/wallpainter/SKILL.md
VIEWER=skills/wallpainter/assets/index.html
COMMANDS=skills/wallpainter/references/commands.md
VERSION=$(sed -n 's/^Skill version: \([0-9.]*\).*/\1/p' $SKILL | head -1)
RAW=https://raw.githubusercontent.com/bausi2k/wallpainter/v$VERSION/
fails=0
NODE=$(whence -p node 2>/dev/null || print -l $HOME/.nvm/versions/node/*/bin/node(N) /opt/homebrew/bin/node(N) | tail -1)

check() {
  if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}

frontmatter() { awk 'NR==1 && $0=="---"{f=1;next} f && $0=="---"{exit} f' "$SKILL"; }
description() { frontmatter | sed -n 's/^description: //p'; }
section() { sed -n "/^## $1\\./,/^## $2\\./p" $SKILL; }

# --- layout and versions ---
check "SKILL.md exists" "[[ -f $SKILL ]]"
check "viewer asset exists" "[[ -f $VIEWER ]]"
check "old wallpainter.skill removed" "[[ ! -e wallpainter.skill ]]"
check "frontmatter name matches folder" "[[ \$(frontmatter | sed -n 's/^name: //p') == wallpainter ]]"
check "frontmatter description 1..1024 chars" "(( \${#\$(description)} > 0 && \${#\$(description)} <= 1024 ))"
check "SKILL.md has a version" "[[ -n '$VERSION' ]]"
check "viewer version matches" "grep -q 'data-wp-version=\"$VERSION\"' $VIEWER"
check "plugin.json version matches" "python3 -c \"import json;assert json.load(open('.claude-plugin/plugin.json'))['version']=='$VERSION'\""
check "README pins the release" "grep -q '$RAW' README.md"
check "all README raw URLs map to repo files" '
  ok=1
  for url in $(grep -o "${RAW}[^ ;\`)\"]*" README.md | sort -u); do
    [[ -e ${url#$RAW} ]] || { echo "  missing: ${url#$RAW}"; ok=0; }
  done
  (( ok ))'
check "SKILL.md has no embedded viewer" "! grep -q -e 'Appendix A' -e 'wallpainter:viewer' -e '<!doctype html>' $SKILL"
check "viewer starts with doctype" "[[ \$(head -1 $VIEWER) == '<!doctype html>' ]]"
check "SKILL.md stays under 17000 characters" "(( \$(wc -c < $SKILL) < 17000 ))"
check "purpose section is gone" "! grep -q '^## 1\\. Purpose' $SKILL"

# --- setup and helper script ---
check "setup copies the viewer" "grep -q 'cp <skill-dir>/assets/index.html' $SKILL"
check "setup copies the helper script" "grep -q 'cp <skill-dir>/scripts/wp.sh' $SKILL"
check "wp.sh is executable" "[[ -x skills/wallpainter/scripts/wp.sh ]]"
check "protocol appends through wp.sh" "grep -q 'wp.sh append' $SKILL && grep -q 'wp.sh code' $SKILL"
check "README lists the helper script" "grep -q 'scripts/wp.sh' README.md"

# --- protocol rules ---
check "rule 1 states a hard limit" "grep -A1 'Never answer with a wall of text' $SKILL | grep -qi 'hard limit'"
check "section 2 says a long reply is never the fallback" "grep -qi 'never the fallback' $SKILL"
check "topics section caps open topics at 5" "section 7 8 | grep -qi 'at most 5 open topics'"
check "topics section asks before the 6th open topic" "section 7 8 | grep -qi '6th'"
check "topics section prefers a step over a topic" "section 7 8 | grep -qi 'step first'"
check "cascade closes only open or blocked sub-topics" "sed -n '/^### Close codes/,/^## 7\\./p' $SKILL | grep -qi 'status .open. or .blocked.'"
check "active sub-topics stay open and are named" "sed -n '/^### Close codes/,/^## 7\\./p' $SKILL | grep -qi 'active.*stay open' && sed -n '/^### Close codes/,/^## 7\\./p' $SKILL | grep -qi 'name them'"
check "new-topic keyword with parent is documented" "grep -q 'neu T2 - ' $SKILL"
check "protocol forbids hand-typed codes" "grep -qi 'never type codes by hand' $SKILL"
check "own code differs from the option codes" "grep -qi 'own code.*differ' $SKILL"
check "wp version is listed and never run by the agent" "grep -q '| .wp version. |' $COMMANDS && grep -qi 'never run the update' $COMMANDS"

# --- chat format ---
check "chat: no bullets, tables or summaries" "section 9 10 | grep -qi 'no bullet'"
check "chat: self-check before sending" "section 9 10 | grep -qi 'self-check'"
check "chat: closing message and tool summaries covered" "section 9 10 | grep -qi 'closing message'"
check "chat: at most 2 open decisions" "section 9 10 | grep -qi 'at most 2 open decisions'"
check "chat: one Next entry" "section 9 10 | grep -qi 'one next entry'"
check "chat: no second question" "section 9 10 | grep -qi 'second question'"
check "chat: template shows the open-topics count" "section 9 10 | grep -q '4/5 open'"
check "chat: line 1 limited to about 160 characters" "section 9 10 | grep -q '160 characters'"
check "chat: command blocks at most 3 lines" "section 9 10 | grep -qi 'at most 3 lines'"
check "chat: longer commands go to a board step" "section 9 10 | grep -qi 'longer command'"
check "chat: nothing between tool calls" "section 9 10 | grep -qi 'between tool calls'"
check "chat: interim text only for errors or questions" "section 9 10 | grep -qi 'errors or questions'"

# --- embedded browser ---
check "setup: the board gets its own tab" "section 3 4 | grep -qi 'own tab'"
check "setup: never navigate the board tab" "section 3 4 | grep -qi 'never navigate'"
check "setup: new tab and tabId for other pages" "section 3 4 | grep -qi 'new tab' && section 3 4 | grep -q 'tabId'"
check "setup: serve gives a stable port per project" "section 3 4 | grep -q 'wp.sh serve' && section 3 4 | grep -qi 'stable port'"

# --- README ---
check "README documents wp version" "grep -q 'wp version' README.md"
check "README mentions the own board tab" "grep -qi 'own tab' README.md"
check "README has an Availability section" "grep -q '^## Availability' README.md"
check "README says users install it themselves" "sed -n '/^## Availability/,/^## /p' README.md | grep -qi 'install it themselves'"
check "README states the noncommercial license limit" "sed -n '/^## Availability/,/^## /p' README.md | grep -qi 'noncommercial'"
check "README says what is not verified" "sed -n '/^## Availability/,/^## /p' README.md | grep -qi 'not verified'"
check "README documents the plugin install" "grep -q 'plugin marketplace add bausi2k/wallpainter' README.md"
check "README is bilingual with matching parts (English first)" "python3 $HERE/readme-parity.py README.md > /dev/null"

# --- commands live in a reference file ---
check "commands.md exists and holds the command table" "[[ -f $COMMANDS ]] && grep -q '| Command | Effect |' $COMMANDS"
check "SKILL.md has no command table, only the list and a pointer" "! grep -q '| Command | Effect |' $SKILL && grep -q 'references/commands.md' $SKILL"
names_all_commands() { local c; for c in "wp off" "wp on" "wp open" "wp new" "focus" "wp show" "wp help" "wp version" "rt"; do grep -q "\`$c" $SKILL || return 1; done; }
check "SKILL.md names every command" "names_all_commands"
check "every install and update command also fetches references/commands.md" "[[ \$(grep -c 'for f in SKILL.md' README.md) -eq \$(grep 'for f in SKILL.md' README.md | grep -c 'references/commands.md') ]] && grep 'for f in SKILL.md' skills/wallpainter/scripts/wp.sh | grep -q 'references/commands.md'"
check "SKILL.md file list mentions references/commands.md" "sed -n 11p $SKILL | grep -q 'references/commands.md'"

# --- timestamps ---
check "wp.sh append stamps ts and the protocol says the agent never writes it" "grep -q 'stamp' skills/wallpainter/scripts/wp.sh && grep -q 'never write .ts. yourself' $SKILL"
check "README documents the timestamps in both languages" "[[ \$(grep -c 'UTC' README.md) -ge 2 ]]"

# --- claude.ai (web) install way ---
check "README has a claude.ai way in both languages" "[[ \$(grep -c '^### 5. claude.ai' README.md) -eq 2 ]]"
check "claude.ai way: capabilities, ZIP command and skill upload are described" "[[ \$(grep -c 'zip -r wallpainter.zip wallpainter' README.md) -eq 2 && \$(grep -c 'Capabilities' README.md) -ge 2 ]]"
check "claude.ai way: sandbox note says to open index.html directly, in both languages" "[[ \$(grep -c 'wp show. does not work' README.md) -ge 1 && \$(grep -c 'wp show. dort nicht' README.md) -ge 1 ]]"
check "README no longer says four ways" "! grep -q 'one of four ways\\|four ways above\\|vier Wege\\|vier Wegen' README.md"

# --- social preview ---
check "social preview is a 1280x640 PNG under 200 KB" "[[ \$(file assets/social-preview.png) == *'1280 x 640'* ]] && (( \$(wc -c < assets/social-preview.png) < 200000 ))"
check "README lists the social preview in both languages" "[[ \$(grep -c 'assets/social-preview.png' README.md) -ge 2 ]]"

# --- topic limit ---
check "board event documents limit (default 5, max 25)" "grep '| .board. |' $SKILL | grep -q 'limit' && grep -q 'max 25' $SKILL"
check "wp limit is listed in commands.md and in the command names" "grep -q '| .wp limit <n>. |' $COMMANDS && grep -q '\`wp limit <n>\`' $SKILL"

# --- wp update ---
check "wp update is listed in commands.md, SKILL.md and README (both languages)" "grep -q '| .wp update. |' $COMMANDS && grep -q '\`wp update\`' $SKILL && [[ \$(grep -c '| .wp update. |' README.md) -eq 2 ]]"
check "wp update never touches state.js and says so" "grep '| .wp update. |' $COMMANDS | grep -q 'state.js'"

# --- ran blocks ---
check "ran is documented: event row, command row, README in both languages" "grep -q '| .ran. |' $SKILL && grep -q '| .ran <ID> <n>. |' $COMMANDS && [[ \$(grep -c '| .ran <ID> <n>. |' README.md) -eq 2 ]]"
check "ran never executes the block and is also set from a matching bash-input" "grep '| .ran <ID> <n>. |' $COMMANDS | grep -qi 'never run' && grep '| .ran <ID> <n>. |' $COMMANDS | grep -q 'bash-input'"

# --- wp show ---
check "protocol lists wp show" "grep -q '| .wp show. |' $COMMANDS && grep -q 'wp.sh serve' $COMMANDS"
check "wp show opens the board in its own tab of the embedded browser" "grep '| .wp show. |' $COMMANDS | grep -qi 'own tab'"
check "wp show falls back to the system browser" "grep '| .wp show. |' $COMMANDS | grep -qi 'system browser'"
check "README lists wp show in both languages" "[[ \$(grep -c '| .wp show. |' README.md) -eq 2 ]]"

# --- comments without a topic (kom) ---
comments() { sed -n '/^### Comments/,/^### Close codes/p' $SKILL; }
check "comments: kom keyword documented with its English form" "comments | grep -q 'kom - ' && comments | grep -q 'com - '"
check "comments: a clear match goes to that topic" "comments | grep -qi 'clear' && comments | grep -qi 'that topic'"
check "comments: an unclear one goes to the Eingang topic with a suggestion" "comments | grep -q 'Eingang' && comments | grep -qi 'suggest'"
check "comments: zu moves a step with a patch" "comments | grep -q 'zu S' && comments | grep -q 'patch'"
check "comments: Eingang does not count as an open topic" "section 7 8 | grep -qi 'Eingang' && section 7 8 | grep -qi 'not count'"
check "README documents kom in both languages" "[[ \$(grep -c 'kom - ' README.md) -ge 2 ]]"

# --- command list and routines ---
check "protocol lists wp help and points to the Commands card" "grep '| .wp help. |' $COMMANDS | grep -q 'Commands'"
check "routines: rt save, run and delete are documented" "grep -q 'rt <key> - <text>' $COMMANDS && grep -q 'rt del <key>' $COMMANDS"
check "routines: events routine and routine-del are in the event reference" "grep -q '| .routine. |' $SKILL && grep -q '| .routine-del. |' $SKILL"
check "routines: built-in up runs wp version" "grep -q 'rt <key> - <text>' $COMMANDS && grep '| .rt <key> - <text>. |' $COMMANDS | grep -q 'wp version'"
check "routines: text comes only from the user" "grep '| .rt <key> - <text>. |' $COMMANDS | grep -qi 'only from the user'"
check "viewer shows the Commands and Routines cards" "grep -q 'id=\"commands\"' $VIEWER && grep -q 'id=\"routines\"' $VIEWER"
check "viewer logic tests pass" "$NODE $HERE/viewer-test.js >/dev/null"
check "README documents wp help and rt in both languages" "[[ \$(grep -c '| .wp help. |' README.md) -eq 2 && \$(grep -c 'rt <key>' README.md) -ge 2 ]]"

# --- hide finished topics ---
check "viewer has the finished-topics toggle with a stored choice" "grep -q 'data-toggle-done' $VIEWER && grep -q 'wp-hide-done' $VIEWER"
check "README explains hiding finished topics in both languages" "grep -q 'n done · show' README.md && grep -q 'n erledigt · anzeigen' README.md"

# --- logo ---
check "logo files exist and are valid XML" "python3 -c \"import xml.dom.minidom as m;[m.parse(f) for f in ('assets/logo-dark.svg','assets/logo-light.svg','assets/favicon.svg')]\""
check "logo files stay outside the skill folder and under 20 KB" "[[ ! -e skills/wallpainter/assets/logo-dark.svg ]] && (( \$(wc -c < assets/logo-dark.svg) < 20000 && \$(wc -c < assets/logo-light.svg) < 20000 ))"
check "README shows the logo for dark and light mode" "grep -q 'assets/logo-dark.svg' README.md && grep -q 'assets/logo-light.svg' README.md && grep -q 'prefers-color-scheme: dark' README.md"
check "banner is the lockup: wordmark, no loose rotated letters" "grep -q '>wallpainter<' assets/logo-dark.svg && grep -q '>wallpainter<' assets/logo-light.svg && ! grep -q 'rotate(' assets/logo-dark.svg && ! grep -q 'rotate(' assets/logo-light.svg"
check "banner lockup is left-aligned" "grep -q 'x=\"46\" y=\"35\"' assets/logo-dark.svg && grep -q 'x=\"214\" y=\"100\"' assets/logo-dark.svg && grep -q 'x=\"214\" y=\"100\"' assets/logo-light.svg"
check "coffee badge is small in both languages" "[[ \$(grep -c 'buymeacoffee.com/bausi2k.*height=\"3[0-9]\"\|height=\"3[0-9]\".*buymeacoffee.com/bausi2k' README.md) -ge 2 ]]"
check "viewer has an inline favicon" "grep -q 'rel=\"icon\"' $VIEWER"

# --- approvals and end-of-turn reason ---
approvals() { sed -n '/^### Approvals/,/^### /p' $SKILL; }
check "approvals: the plan is a decision with Start, Cancel and the own code" "approvals | grep -q 'Start' && approvals | grep -q 'Cancel' && approvals | grep -qi 'own code'"
check "approvals: Cancel drops the topic or step with a note" "approvals | grep -q 'dropped' && approvals | grep -qi 'note'"
check "approvals: free text like go still works" "approvals | grep -qi 'go'"
check "chat: the last line says why the turn ends" "section 9 10 | grep -qi 'why the turn ends'"
check "README documents approvals in both languages" "[[ \$(grep -c 'Start.*Cancel\|Starten.*Abbrechen' README.md) -ge 2 ]]"

# --- plugin ---
check "marketplace.json lists the plugin with source ./" "python3 -c \"import json;d=json.load(open('.claude-plugin/marketplace.json'));assert d['name']=='wallpainter' and d['plugins'][0]['name']=='wallpainter' and d['plugins'][0]['source']=='./'\""
check "hooks.json registers a SessionStart hook" "python3 -c \"import json;d=json.load(open('hooks/hooks.json'));c=d['hooks']['SessionStart'][0]['hooks'][0]['command'];assert c.count('hooks/session-start.sh')==1 and 'CLAUDE_PLUGIN_ROOT' in c\""
check "session-start script is executable" "[[ -x hooks/session-start.sh ]]"
check "hook output is valid JSON under 10000 characters" "bash hooks/session-start.sh | python3 -c \"import json,sys;d=json.load(sys.stdin)['hookSpecificOutput'];assert d['hookEventName']=='SessionStart' and 0<len(d['additionalContext'])<10000 and 'wallpainter' in d['additionalContext']\""
check "claude plugin validate passes" "claude plugin validate . >/dev/null 2>&1"

echo "---"
(( fails == 0 )) && echo "ALL PASS" || echo "$fails FAILED"
exit $(( fails > 0 ))
