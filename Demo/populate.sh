#!/bin/bash
# Fills the core with terminals running real programs, so every screen of the
# app has something live in it. Runs as `demo` each time the core starts.
#
# No AI agent runs here, deliberately: one needs an API key, and anyone who
# pairs has a shell that could read it. See docs/demo-host.md.
set -euo pipefail

# The core's socket appears a moment after it starts. Connected to directly:
# any `hc` command finding no core would start a second one.
python3 - ~/.local/state/herdr-core/default/default.sock <<'EOF'
import socket, sys, time
for _ in range(60):
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.connect(sys.argv[1])
        sys.exit(0)
    except OSError:
        time.sleep(0.5)
sys.exit("demo: the core did not start")
EOF

# list live|finished → prints the names of live terminals, or the addresses of
# finished ones
list() {
    hc ls --all --json | python3 -c '
import json, sys
live = sys.argv[1] == "live"
for t in json.load(sys.stdin)["terminals"]:
    if (t["state"] == "live") == live:
        print(t.get("name") or t["address"] if live else t["address"])' "$1"
}

# A stopped core leaves its terminals listed as finished.
for address in $(list finished); do
    hc rm "$address" >/dev/null
done

# A core that was killed, not stopped, leaves its terminals running and the
# next one takes them back, so only what is missing is started.
existing=$(list live)
run() {    # run <name> <cwd> <command> [args…]
    local name=$1 cwd=$2
    shift 2
    grep -qx -- "$name" <<<"$existing" && return
    hc run --bg --no-parent --no-notify --name "$name" --cwd "$cwd" -- "$@" >/dev/null
}

web=$HOME/projects/web-app    # absolute: hc does not expand ~
# A real server, and a client polling it, so the log moves.
run web-app "$web" python3 -m http.server 3000 --bind 127.0.0.1 --directory public
run traffic "$web" ./scripts/traffic.sh
# A test suite that reruns, so its screen keeps changing.
run tests "$web" ./scripts/watch-tests.sh
run system "$HOME" htop
# A shell at its prompt with something to look at, for typing. The app titles a
# terminal by the title its program sets, then by its name, and Debian's
# .bashrc sets `demo@bleat-demo: ~`; without it the row reads "notes".
run notes "$web" bash -c 'cat WELCOME.txt; PS1="\u@\h:\w\$ " exec bash --norc'

# Read the host back rather than trust each reply: a program that cannot run
# exits a moment after it starts. Only these five, unless a killed core's
# terminals were taken back with a visitor's own among them.
sleep 2
expected=$'notes\nsystem\ntests\ntraffic\nweb-app'
actual=$(list live | sort)
if [[ -n "$existing" ]]; then
    actual=$(grep -xF -- "$expected" <<<"$actual" || true)
fi
if [[ "$actual" != "$expected" ]]; then
    echo "demo: populated wrong: $(tr '\n' ' ' <<<"$actual")" >&2
    exit 1
fi
echo "demo: populated $(wc -l <<<"$actual" | tr -d ' ') terminals"
