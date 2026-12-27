#!/bin/bash
# Opens the app the way a downloaded copy opens: first before it's allowed, then after "Open Anyway".
# Marks the copy it's given as downloaded. Usage: Tools/first-open.sh <CardForge.app> <output folder>
set -uo pipefail
app=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
tool=$(mktemp -d)/window-id
swiftc -O "$here/window-id.swift" -o "$tool"
sw_vers -productVersion
spctl --status
spctl --assess --type execute -v "$app"
stamp=$(printf %x "$(date +%s)")

# 0081: downloaded, not yet allowed. 00c1: allowed by the person using the Mac.
for state in 0081 00c1; do
  xattr -r -w com.apple.quarantine "$state;$stamp;Safari;" "$app"
  # For a blocked app, `open` waits until someone closes the warning.
  open -n -a "$app" & opener=$!
  for i in $(seq 1 30); do
    pid=$(pgrep -nx CardForge) && "$tool" "$pid" >/dev/null 2>&1 && break
    sleep 1
  done
  screencapture -x "$out/first-open-$state.png"
  if [ -n "$pid" ] && "$tool" "$pid" >/dev/null 2>&1; then
    echo "$state: window after about $i s"; opened=yes
  else
    echo "$state: no window after 30 s, process: $(ps -o pid=,stat=,etime= -p "${pid:-0}")"; opened=no
    [ -n "$pid" ] && sample "$pid" 2 -file "$out/first-open-$state.txt" >/dev/null 2>&1
  fi
  [ -n "$pid" ] && kill "$pid"
  kill "$opener" 2>/dev/null
  pkill -x CoreServicesUIAgent # closes the warning
  sleep 2
done
xattr -r -d com.apple.quarantine "$app"
[ "$opened" = yes ]
