#!/bin/bash
# Opens each screen of a built app and captures its window.
# Usage: Tools/screenshots.sh <CardForge.app> <output folder>
# The terminal needs Screen Recording permission. Uses a separate home folder, so your own cards are untouched.
set -uo pipefail
bin="$1/Contents/MacOS/CardForge" out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
home=$(mktemp -d)
swiftc -O "$here/window-id.swift" -o "$home/window-id"

shot() { # name, seconds to wait, arguments…
  local name=$1 wait=$2; shift 2
  CFFIXED_USER_HOME="$home" "$bin" -ApplePersistenceIgnoreState YES "$@" 2>"$out/$name.log" &
  local pid=$!
  sleep "$wait"
  if ! kill -0 $pid 2>/dev/null; then echo "$name: the app quit early"; cat "$out/$name.log"; return 1; fi
  # Sheets are windows of their own, so those need the whole screen.
  local target=(-l "$("$home/window-id" $pid)")
  case " $* " in *" -sheet "*) target=() ;; esac
  screencapture -x -o ${target[@]+"${target[@]}"} "$out/$name.png" && echo "$name ok, $(ps -o rss= -p $pid | awk '{printf "%d MB", $1/1024}')"
  kill $pid; wait $pid 2>/dev/null
  [ -s "$out/$name.log" ] || rm -f "$out/$name.log"
}
failed=0
shot gallery 25 -screen gallery || failed=1
shot studio 14 -screen studio -design platinum-titanium || failed=1
shot studio-carbon 14 -screen studio -design forged-carbon || failed=1
shot create 12 -screen create || failed=1
shot editor 16 -screen create -design nero-marble || failed=1
shot mycards 10 -screen myCards || failed=1
shot favorites 8 -screen favorites || failed=1
shot device 14 -screen device || failed=1
shot settings 8 -screen settings || failed=1
shot pass 12 -screen studio -design black-gold -sheet pass -passKind card || failed=1
shot tickets 12 -screen studio -design neon-district -sheet pass -passKind event || failed=1
shot export 12 -screen studio -design lapis -sheet export || failed=1
shot gallery-light 25 -screen gallery -appearance light || failed=1
shot studio-light 14 -screen studio -design bullion -appearance light || failed=1
shot editor-light 14 -screen create -design damascus -appearance light || failed=1
rm -rf "$home"
exit $failed
