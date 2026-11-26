#!/bin/sh
# Self-test without a microphone or a remote host: fake `rec` and `ssh` on PATH. Run on a Mac: ./test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'kill $srv 2>/dev/null || true; rm -rf "$t"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

# fake rec: endless 0x2a bytes, remembers its pid
cat > "$t/rec" <<EOF
#!/bin/sh
echo \$\$ > "$t/rec.pid"
exec python3 -c 'import sys
while True: sys.stdout.buffer.write(b"*" * 4096); sys.stdout.flush()'
EOF
# fake ssh: records its arguments
printf '#!/bin/sh\necho "$@" > "%s/ssh.args"\n' "$t" > "$t/ssh"
chmod +x "$t/rec" "$t/ssh"

read_bytes() { # read_bytes PORT N -> prints "<bytes received> <seconds until EOF or N bytes>"
	python3 - "$@" <<'EOF'
import socket, sys, time
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
want, got, t0 = int(sys.argv[2]), b"", time.time()
while len(got) < want:
    d = s.recv(65536)
    if not d: break
    got += d
assert set(got) <= {42}, "unexpected bytes"
s.close()
print(len(got), round(time.time() - t0, 1))
EOF
}

# 1. audio arrives, and hanging up stops rec
PATH="$t:$PATH" MIC_SERVE_NOTIFY=0 MIC_SERVE_PORT=47899 MIC_SERVE_MAX_SEK=30 "$here/mic-serve" > "$t/log" 2>&1 &
srv=$!
i=0; until [ -s "$t/log" ]; do i=$((i+1)); [ $i -lt 500 ] || fail "mic-serve did not start"; sleep 0.01; done
set -- $(read_bytes 47899 100000)
[ "$1" -ge 100000 ] || fail "only $1 bytes"
i=0; while kill -0 "$(cat "$t/rec.pid")" 2>/dev/null; do i=$((i+1)); [ $i -lt 300 ] || fail "rec still running after hang-up"; sleep 0.01; done
kill $srv; wait $srv 2>/dev/null || true

# 2. the time limit ends a recording nobody hangs up
PATH="$t:$PATH" MIC_SERVE_NOTIFY=0 MIC_SERVE_PORT=47899 MIC_SERVE_MAX_SEK=1 "$here/mic-serve" > "$t/log" 2>&1 &
srv=$!
i=0; until grep -q listening "$t/log" 2>/dev/null; do i=$((i+1)); [ $i -lt 500 ] || fail "mic-serve did not start"; sleep 0.01; done
set -- $(read_bytes 47899 999999999999)
awk -v s="$2" 'BEGIN { exit !(s >= 0.8 && s <= 3) }' || fail "time limit: ended after $2 s"
kill $srv; wait $srv 2>/dev/null || true

# 3. arecord stand-in: version, probe never connects, recording goes to the configured host, no host is an error
"$here/arecord" --version | grep -q mic-serve || fail "--version"
PATH="$t:$PATH" MIC_SERVE_HOST=mac "$here/arecord" -f S16_LE -r 16000 -c 1 -t raw /dev/null
[ ! -e "$t/ssh.args" ] || fail "probe connected"
PATH="$t:$PATH" MIC_SERVE_HOST=mac "$here/arecord" -f S16_LE -r 16000 -c 1 -t raw -q -
grep -q "mac exec nc 127.0.0.1 47811" "$t/ssh.args" || fail "ssh args: $(cat "$t/ssh.args")"
if HOME="$t" MIC_SERVE_HOST= "$here/arecord" -t raw - 2>/dev/null; then fail "no host must fail"; fi

echo "mic-serve: tests ok"
