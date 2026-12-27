#!/bin/bash
# Opens each screen of a built app and captures its window.
# Usage: Tools/screenshots.sh <CardForge.app> <output folder>
# Set SHOTS to a list of names to take only those.
# The terminal needs Screen Recording permission. Uses a separate home folder, so your own cards are untouched.
set -uo pipefail
app=$(cd "$1" && pwd) out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
home=$(mktemp -d)
swiftc -O "$here/window-id.swift" -o "$home/window-id"
# Hosted machines start with a very small display.
[ -n "${CI:-}" ] && "$home/window-id" --largest-display

shot() { # name, seconds to wait, arguments…
  local name=$1 wait=$2; shift 2
  case " ${SHOTS:-$name} " in *" $name "*) ;; *) return 0 ;; esac
  # `open` brings the app to the front, as a person would.
  open -n -a "$app" --env CFFIXED_USER_HOME="$home" --args -ApplePersistenceIgnoreState YES "$@"
  sleep "$wait"
  local pid; pid=$(pgrep -nx CardForge) || { echo "$name: the app quit early"; return 1; }
  # Sheets are windows of their own, so those need the whole screen.
  local target=(-l "$("$home/window-id" $pid)")
  case " $* " in *" -sheet "*) target=() ;; esac
  screencapture -x -o ${target[@]+"${target[@]}"} "$out/$name.png" && echo "$name ok, $(ps -o rss= -p $pid | awk '{printf "%d MB", $1/1024}')"
  kill $pid; while kill -0 $pid 2>/dev/null; do sleep 0.2; done
}
failed=0
shot gallery 12 -screen gallery || failed=1
shot studio 9 -screen studio -design platinum-titanium -studioMode single || failed=1
shot studio-carbon 9 -screen studio -design forged-carbon || failed=1
shot studio-stack 9 -screen studio -design rosette-navy -studioMode stack || failed=1
shot studio-wallet 12 -screen studio -design rose-gold -studioMode wallet || failed=1
shot studio-compare 9 -screen studio -design burnt-titanium -studioMode compare || failed=1
shot create 7 -screen create || failed=1
shot editor 9 -screen create -design nero-marble || failed=1
shot mycards 7 -screen myCards || failed=1
shot favorites 7 -screen favorites || failed=1
shot device 9 -screen device || failed=1
shot settings 7 -screen settings || failed=1
shot link 9 -screen studio -design lapis -sheet pass -passKind link -linkAddress example.com/tickets -linkTitle "Get tickets" -linkName "Night Owl" || failed=1
shot pass 7 -screen studio -design black-gold -sheet pass -passKind card || failed=1
# A made-up show, so the ticket has something on it. Dates count seconds from 2001.
show=$(printf '%s' '{"organization":"Night Owl Presents","summary":"","logoText":"","serial":"1","fields":[],"barcodeFormat":"PKBarcodeFormatQR","barcodeMessage":"","foreground":{"r":1,"g":1,"b":1},"background":{"r":0,"g":0,"b":0},"event":{"id":"5B1E9E0A-3D0C-4C43-9A0B-6E1B0F1C2D3E","name":"The Long Way Home","kind":"PKEventTypeLivePerformance","performers":"Mara Vale, Low Tide","venue":"Union Hall","start":827197200,"end":827208000,"timeZone":"America/Chicago"}}' | xxd -p | tr -d '\n')
shot tickets 7 -screen studio -design neon-district -sheet pass -passKind event -lastEventPass "<$show>" || failed=1
shot export 7 -screen studio -design lapis -sheet export || failed=1
shot gallery-light 12 -screen gallery -appearance light || failed=1
shot studio-light 9 -screen studio -design bullion -appearance light || failed=1
shot editor-light 9 -screen create -design damascus -appearance light || failed=1
rm -rf "$home"
exit $failed
