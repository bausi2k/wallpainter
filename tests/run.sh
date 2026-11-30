#!/bin/zsh
# Runs all checks. Usage: tests/run.sh
HERE=${0:A:h}
rc_all=0
for t in structure-test.sh wp-script-test.sh; do
  echo "== $t"
  zsh "$HERE/$t" || rc_all=1
done
exit $rc_all
