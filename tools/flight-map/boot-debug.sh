#!/bin/bash
# usage: boot-debug.sh <jak2|jak3> <mod dir> <iso dir> <command that starts the game in debug mode>
#   <mod dir>   the built mod (goalc is run from it)     <iso dir>   the extracted game (goalc --iso-path)
#   the last argument is run with `bash -c`, for example "cd <mod dir> && ./gk --game jak2 -- -boot -fakeiso -debug"
# Linux, with tmux. Starts a goalc REPL in tmux (socket goal2/goal3, session goal) and builds the game code, starts
# the game, connects the REPL to it and loads fs-mapscan.gc. Then run mapscan.sh.
[ $# -ge 4 ] || { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
game=$1; mod=$2; iso=$3; start=$4; sock=goal${game#jak}; port=$([ $game = jak2 ] && echo 8113 || echo 8114)
log=${TMPDIR:-/tmp}/goalc-$sock.log
for p in $(pgrep -x gk); do kill $p; done; sleep 2
if ! tmux -L $sock has-session -t goal 2>/dev/null; then
  : > $log
  repl="cd $mod && ./goalc --game $game --iso-path $iso 2>&1 | tee $log; sleep 36000"
  if command -v systemd-run >/dev/null; then
    # its own unit, so the REPL outlives the login session that started it
    systemd-run --user --unit=goalc-$sock-$(date +%s) --collect -p KillMode=none -p RemainAfterExit=yes tmux -L $sock new-session -d -s goal "$repl"
  else
    tmux -L $sock new-session -d -s goal "$repl"
  fi
  until [ -s $log ]; do sleep 1; done; sleep 3
  tmux -L $sock send-keys -t goal '(mi)' Enter
  until tr '\r' '\n' < $log | grep -qE 'Successfully built|Build failed|Compilation Error'; do sleep 3; done
else
  tmux -L $sock send-keys -t goal C-c; sleep 1; tmux -L $sock send-keys -t goal "" Enter
fi
(bash -c "$start" >/dev/null 2>&1 &)
for i in $(seq 1 60); do sleep 3; ss -tln | grep -q $port && break; done; sleep 30
tmux -L $sock send-keys -t goal "(lt)" Enter; sleep 5
tmux -L $sock send-keys -t goal "(ml \"goal_src/$game/fs-mapscan.gc\")" Enter; sleep 7
pgrep -x gk >/dev/null && echo "$game up" || echo "$game DEAD"
