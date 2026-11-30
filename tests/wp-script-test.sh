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
check "version: prints the update command with the latest tag" "[[ '$out' == *'v2.10.0/skills/wallpainter'* && '$out' == *'for f in SKILL.md scripts/wp.sh assets/index.html'* ]]"
check "version: does not change the skill folder" "[[ \$(cat $SK/SKILL.md $SK/assets/index.html | cksum) == '$sum_before' ]]"

printf 'x\nSkill version: 2.10.0 · License\n' > $SK/SKILL.md
out=$(WP_REMOTE=$R sh $WP version $SK 2>&1)
check "version: up to date prints no update command" "[[ '$out' == *'up to date'* && '$out' != *'curl'* ]]"

printf 'x\nSkill version: 2.1.0 · License\n' > $SK/SKILL.md
out=$(WP_REMOTE=$T/does-not-exist sh $WP version $SK 2>&1); rc=$?
check "version: offline remote gives latest unknown, exit 0, no update command" "[[ $rc -eq 0 && '$out' == *'latest: unknown'* && '$out' != *'curl'* ]]"

sh $WP version $T/no-skill-here >/dev/null 2>&1; rc=$?
check "version: missing skill folder is an error" "[[ $rc -ne 0 ]]"

echo "---"
(( fails == 0 )) && echo "ALL PASS" || echo "$fails FAILED"
exit $(( fails > 0 ))
