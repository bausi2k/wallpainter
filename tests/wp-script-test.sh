#!/bin/zsh
# Functional tests for skills/wallpainter/scripts/wp.sh. Usage: tests/wp-script-test.sh [repo-root]
HERE=${0:A:h}
ROOT=${1:-$HERE/..}
WP="$ROOT/skills/wallpainter/scripts/wp.sh"
T=$(mktemp -d)
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi }

printf 'W({t:"board", title:"x", lang:"de"})\nW({t:"topic", id:"T1", title:"a", close:"aaaa", qa:"bbbb"})\n' > $T/state.js

# --- code ---
check "code prints 4 hex chars" "[[ \$(sh $WP code $T/state.js) =~ ^[0-9a-f]{4}\$ ]]"
check "code is not already in the state" "! grep -q \"\\\"\$(sh $WP code $T/state.js)\\\"\" $T/state.js"
check "code never looks numeric only" "for i in 1 2 3 4 5 6 7 8 9 10; do [[ \$(sh $WP code $T/state.js) =~ ^[0-9]{4}\$ ]] && exit 1; done; true"

# --- append ---
cat <<'WPEOF' | sh $WP append $T/state.js >/dev/null 2>&1
W({t:"topic", id:"T2", title:"b", close:"cccc", qa:"dddd"})
W({t:"step", id:"S1", in:"T2", kind:"note", title:"n", md:"x"})
WPEOF
check "valid events are appended" "grep -q 'id:\"T2\"' $T/state.js && [[ \$(wc -l < $T/state.js) -eq 4 ]]"

cp $T/state.js $T/before.js
printf 'W({t:"step", id:"S2", in:"T2", md:"oops})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "syntax error is rejected with non-zero exit" "[[ $rc -ne 0 ]]"
check "syntax error leaves the state unchanged" "cmp -s $T/state.js $T/before.js"

printf 'W({t:"topic", id:"T3", title:"c", close:"aaaa", qa:"eeee"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "a code already on the board is rejected" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/before.js"

printf 'W({t:"topic", id:"T3", title:"c", close:"ffff", qa:"ffff"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "the same new code twice in one batch is rejected" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/before.js"

printf 'W({t:"answer", d:"D1", c:"aaaa"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "answer events may reuse existing codes" "[[ $rc -eq 0 ]] && grep -q 't:\"answer\"' $T/state.js"

printf 'W({"t": "topic", "id": "T9", "title": "j", "close": "1a2b", "qa": "3c4d"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "JSON-style events are accepted" "[[ $rc -eq 0 ]]"

# --- timestamps ---
before_lines=$(wc -l < $T/state.js)
cp $T/state.js $T/pre.js
printf 'W({t:"step", id:"S7", in:"T2", kind:"note", title:"n", md:"x"})\nW({"t": "next", "items": []})\n' | sh $WP append $T/state.js >/dev/null 2>&1
check "append stamps every new event with a UTC ts" "[[ \$(tail -n 2 $T/state.js | grep -c '\"ts\":\"20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z\"') -eq 2 ]]"
check "stamped events stay valid JavaScript" "{ echo 'function W(){}'; cat $T/state.js; } > $T/stamped.js && node --check $T/stamped.js"
check "older lines are not rewritten" "cmp -s <(head -n $before_lines $T/state.js) $T/pre.js"
printf 'W({t:"step", id:"S8", in:"T2", kind:"note", title:"n", md:"x", ts:"2020-01-01T00:00:00Z"})\n' | sh $WP append $T/state.js >/dev/null 2>&1
check "an event that already has a ts keeps it" "tail -n 1 $T/state.js | grep -q '2020-01-01T00:00:00Z' && [[ \$(tail -n 1 $T/state.js | grep -o 'ts' | wc -l) -eq 1 ]]"

# --- strict code shape ---
cp $T/state.js $T/strict-before.js
for bad in 'ad0fx' 'zzzz' 'AB12' 'abc'; do
  printf 'W({t:"ask", id:"D1", in:"T1", q:"x", opts:[{c:"1111",h:"a"},{c:"2222",h:"b"}], own:"%s"})\n' "$bad" | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
  check "malformed own code '$bad' is rejected, nothing written" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/strict-before.js"
done
printf 'W({t:"topic", id:"T7", title:"x", close:"12345", qa:"9f9f"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "malformed close code is rejected" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/strict-before.js"
printf 'W({t:"topic", id:"T7", title:"x", close:"7e7e", qa:"zz12"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "malformed question code is rejected" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/strict-before.js"
printf 'W({t:"ask", id:"D1", in:"T1", q:"x", opts:[{c:"5555",h:"a"},{c:"6666",h:"b"}], own:"5555"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "own code equal to an option code is rejected" "[[ $rc -ne 0 ]] && cmp -s $T/state.js $T/strict-before.js"
printf 'W({t:"ask", id:"D1", in:"T1", q:"x", opts:[{c:"7777",h:"a"},{c:"8888",h:"b"}], own:"9999"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "a well-formed ask is still accepted" "[[ $rc -eq 0 ]]"
printf 'W({t:"step", id:"S5", in:"T1", kind:"note", title:"c: 12 and own: x", md:"close: later"})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "plain text mentioning those words in md is not mistaken for a code" "[[ $rc -eq 0 ]]"

# --- version: read-only comparison against the tags of a (local test) remote ---
R=$T/remote; mkdir -p $R && git -C $R init -q && git -C $R -c user.name=t -c user.email=t@t commit -q --allow-empty -m c
for v in v2.0.0 v2.9.0 v2.10.0; do git -C $R -c user.name=t -c user.email=t@t tag $v; done
SK=$T/skill; mkdir -p $SK/scripts $SK/assets
printf 'x\nSkill version: 2.1.0 · License\n' > $SK/SKILL.md; echo a > $SK/assets/index.html
sum_before=$(cat $SK/SKILL.md $SK/assets/index.html | cksum)

out=$(WP_REMOTE=$R sh $WP version $SK 2>&1); rc=$?
check "version: exits 0" "[[ $rc -eq 0 ]]"
check "version: reports the installed version" "[[ '$out' == *'installed: 2.1.0'* ]]"
check "version: finds the highest tag (2.10.0 beats 2.9.0)" "[[ '$out' == *'latest: 2.10.0'* ]]"
check "version: says an update is available" "[[ '$out' == *'update available'* ]]"
check "version: prints the update command with the latest tag" "[[ '$out' == *'v2.10.0/skills/wallpainter'* && '$out' == *'for f in SKILL.md references/commands.md scripts/wp.sh assets/index.html'* ]]"
check "version: does not change the skill folder" "[[ \$(cat $SK/SKILL.md $SK/assets/index.html | cksum) == '$sum_before' ]]"

printf 'x\nSkill version: 2.10.0 · License\n' > $SK/SKILL.md
out=$(WP_REMOTE=$R sh $WP version $SK 2>&1)
check "version: up to date prints no update command" "[[ '$out' == *'up to date'* && '$out' != *'curl'* ]]"

printf 'x\nSkill version: 2.1.0 · License\n' > $SK/SKILL.md
out=$(WP_REMOTE=$T/does-not-exist sh $WP version $SK 2>&1); rc=$?
check "version: offline remote gives latest unknown, exit 0, no update command" "[[ $rc -eq 0 && '$out' == *'latest: unknown'* && '$out' != *'curl'* ]]"

sh $WP version $T/no-skill-here >/dev/null 2>&1; rc=$?
check "version: missing skill folder is an error" "[[ $rc -ne 0 ]]"

# --- serve / stop: one local server per project on a stable free port ---
mkdir -p $T/boardA $T/boardB $T/boardC
for d in boardA boardB boardC; do echo '<html>board</html>' > $T/$d/index.html; echo "// $d marker" > $T/$d/state.js; done

urlA=$(sh $WP serve $T/boardA 2>&1); rc=$?
check "serve: exits 0 and prints a localhost URL in 8766-8799" "[[ $rc -eq 0 && '$urlA' =~ ^http://localhost:87(6[6-9]|[7-9][0-9])/\$ ]]"
check "serve: the server answers with the board files" "curl -s -m 3 '${urlA}state.js' | grep -q 'boardA marker'"
pidA=$(cut -d' ' -f1 $T/boardA/.server 2>/dev/null)
urlA2=$(sh $WP serve $T/boardA 2>&1)
check "serve: a second call reuses the running server (same URL and process)" "[[ '$urlA2' == '$urlA' && \$(cut -d' ' -f1 $T/boardA/.server) == '$pidA' ]]"

kill $pidA 2>/dev/null; sleep 0.5
urlA3=$(sh $WP serve $T/boardA 2>&1)
check "serve: a dead server (stale pid file) is restarted" "curl -s -m 3 '${urlA3}state.js' | grep -q 'boardA marker' && [[ \$(cut -d' ' -f1 $T/boardA/.server) != '$pidA' ]]"

urlB=$(sh $WP serve $T/boardB 2>&1)
check "serve: two projects run side by side on different ports" "[[ '$urlB' != '${urlA3}' ]] && curl -s -m 3 '${urlB}state.js' | grep -q 'boardB marker' && curl -s -m 3 '${urlA3}state.js' | grep -q 'boardA marker'"

busy_port=${urlA3#http://localhost:}; busy_port=${busy_port%/}
urlC=$(WP_PORT_START=$busy_port sh $WP serve $T/boardC 2>&1)
check "serve: a busy start port is skipped for the next free one" "[[ '$urlC' != 'http://localhost:$busy_port/' ]] && curl -s -m 3 '${urlC}state.js' | grep -q 'boardC marker'"

sh $WP stop $T/boardA >/dev/null 2>&1; sleep 0.5
check "stop: the server is gone afterwards" "! curl -s -m 2 '${urlA3}state.js' >/dev/null 2>&1"
check "stop: calling it again is harmless" "sh $WP stop $T/boardA >/dev/null 2>&1"
sh $WP stop $T/boardB >/dev/null 2>&1; sh $WP stop $T/boardC >/dev/null 2>&1

sh $WP serve $T/does-not-exist >/dev/null 2>&1; rc=$?
check "serve: a missing board folder is an error" "[[ $rc -ne 0 ]]"

# --- ran event ---
printf 'W({"t":"ran","in":"S1","n":2})\n' | sh $WP append $T/state.js >/dev/null 2>&1; rc=$?
check "a ran event is appended and stamped" "[[ $rc -eq 0 ]] && tail -1 $T/state.js | grep -q '\"ts\":.*\"t\":\"ran\"'"

# --- update (project copy) ---
SK=$T/skill; BD=$T/projboard
mkdir -p $SK/assets $SK/scripts $BD
printf 'Skill version: 9.9.9 · x\n' > $SK/SKILL.md
printf '<html data-wp-version="9.9.9">new viewer</html>\n' > $SK/assets/index.html
printf '#!/bin/sh\n# new helper\n' > $SK/scripts/wp.sh
printf '<html data-wp-version="1.0.0">old viewer</html>\n' > $BD/index.html
printf '#!/bin/sh\n# old helper\n' > $BD/wp.sh
printf 'W({t:"board", title:"keep me", lang:"de"})\n' > $BD/state.js
cp $BD/state.js $T/state-before.js
out=$(sh $WP update $SK $BD 2>&1); rc=$?
check "update: reports old and new version" "[[ $rc -eq 0 && \"\$out\" == *'1.0.0 -> 9.9.9'* ]]"
check "update: viewer and helper are replaced" "cmp -s $SK/assets/index.html $BD/index.html && cmp -s $SK/scripts/wp.sh $BD/wp.sh"
check "update: state.js is never touched" "cmp -s $BD/state.js $T/state-before.js"
check "update: no temp files are left behind" "[[ \$(ls $BD | wc -l) -eq 3 ]]"
out=$(sh $WP update $SK $BD 2>&1)
check "update: a second run says up to date" "[[ \"\$out\" == *'up to date'* ]]"
printf '<html>no version attribute</html>\n' > $BD/index.html
out=$(sh $WP update $SK $BD 2>&1)
check "update: a copy without a version attribute is updated" "[[ \"\$out\" == *'unknown -> 9.9.9'* ]]"
printf '<html data-wp-version="99.0.0">newer copy</html>\n' > $BD/index.html
printf '#!/bin/sh\n# newer helper\n' > $BD/wp.sh
cp $BD/index.html $T/newer-index.html
out=$(sh $WP update $SK $BD 2>&1); rc=$?
check "update: a newer project copy is never downgraded" "[[ $rc -eq 0 && \"\$out\" == *'newer'* ]] && cmp -s $BD/index.html $T/newer-index.html"
check "update: a numerically newer copy wins over a longer old one (2.10.0 vs 2.9.0)" "printf '<html data-wp-version=\"2.10.0\">x</html>\n' > $BD/index.html; printf 'Skill version: 2.9.0 · x\n' > $SK/SKILL.md; sh $WP update $SK $BD 2>&1 | grep -q newer; r=\$?; printf 'Skill version: 9.9.9 · x\n' > $SK/SKILL.md; [[ \$r -eq 0 ]]"
printf '<html>no version attribute</html>\n' > $BD/index.html
sh $WP update $T/nope $BD >/dev/null 2>&1; rc=$?
check "update: a missing skill folder is an error" "[[ $rc -ne 0 ]]"
sh $WP update $SK $T/no-board >/dev/null 2>&1; rc=$?
check "update: a missing board folder is an error" "[[ $rc -ne 0 ]]"

echo "---"
(( fails == 0 )) && echo "ALL PASS" || echo "$fails FAILED"
exit $(( fails > 0 ))
