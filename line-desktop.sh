#!/usr/bin/env bash
# Start LINE under Wine, first making its Wine prefix where there is none.
# package.nix sets client, no_shadow, set_theme, thai_font, thai_files, version
# and dpi ahead of this.
# shellcheck disable=SC2154
set -euo pipefail

prefix=${LINE_DESKTOP_PREFIX:-${XDG_DATA_HOME:-$HOME/.local/share}/line-desktop}
user=$(id -un)
line=drive_c/users/$user/AppData/Local/LINE

export WINEDEBUG=${WINEDEBUG:--all}
# Programs and libraries Wine is not to load:
# - LineUpdater.exe would replace this LINE with 26.x, which refuses Wine
# - winemenubuilder.exe would add menu entries of its own beside ours
# - mscoree and mshtml would offer to install .NET and a browser engine,
#   neither of which LINE uses
export WINEDLLOVERRIDES="LineUpdater.exe,winemenubuilder.exe,mscoree,mshtml="

portal=(--session --dest org.freedesktop.portal.Desktop
  --object-path /org/freedesktop/portal/desktop)

# Have LINE's "System setting" be dark or light as the desktop is now.
apply_theme() {
  local light=1 scheme
  scheme=$(gdbus call "${portal[@]}" --timeout 2 \
    --method org.freedesktop.portal.Settings.ReadOne \
    org.freedesktop.appearance color-scheme 2>/dev/null) || true
  if [[ $scheme == *"uint32 1>"* ]]; then light=0; fi
  wine "$set_theme" "$light"
}

# What LINE's installer would put in the registry: LINE reads where it is from
# there, and refuses to start without. Also the scale, and the font for Thai:
# where LINE's own lacks a letter, Qt tries Arial Unicode MS before any other.
settings() {
  local bin="C:\\\\users\\\\$user\\\\AppData\\\\Local\\\\LINE\\\\bin"
  cat <<EOF
Windows Registry Editor Version 5.00

[HKEY_CURRENT_USER\\Software\\LINE Corporation\\LINE]
"InstallDir"="$bin\\\\current"
"LauncherPath"="$bin\\\\LineLauncher.exe"
"NewVersionCandidate"="$version"

[HKEY_CURRENT_USER\\Control Panel\\Desktop]
"LogPixels"=dword:$(printf %08x "$dpi")

[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]
"Arial Unicode MS"="$thai_font"

[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts]
"LINE Desktop Thai Regular (TrueType)"="line-desktop-thai-Regular.ttf"
"LINE Desktop Thai Bold (TrueType)"="line-desktop-thai-Bold.ttf"
EOF
}

# Import the settings into the prefix, unless it has these very ones.
apply_settings() {
  local file=$WINEPREFIX/line-desktop.reg
  settings >"$file.new"
  if ! cmp --quiet "$file.new" "$file"; then
    wine regedit /S "Z:$file.new" {lock}>&-
    mv "$file.new" "$file"
  fi
}

# One at a time: a second start waits here for the first to set LINE up. Wine
# is started without the lock, as its server would hold it while LINE runs.
mkdir -p "$(dirname "$prefix")"
exec {lock}>"$prefix.lock"
flock "$lock"

# The prefix is made beside its place and moved there when it is complete, so
# that one cut short is never mistaken for one that works.
if [[ ! -e $prefix ]]; then
  echo "line-desktop: setting LINE up in $prefix" >&2
  rm -rf "$prefix.new"
  WINEPREFIX=$prefix.new DISPLAY='' WAYLAND_DISPLAY='' wineboot --init >&2 {lock}>&-
  WINEPREFIX=$prefix.new wineserver --wait
  mkdir -p "$prefix.new/$line/Data"
  mv -T "$prefix.new" "$prefix"
fi

export WINEPREFIX=$prefix

# LINE itself stays in the Nix store; only what it writes is in the prefix. It
# insists on being able to write to bin, which therefore is a real folder.
mkdir -p "$prefix/$line/bin"
ln -sfn "$client" "$prefix/$line/bin/current"
ln -sfn current/LineLauncher.exe "$prefix/$line/bin/LineLauncher.exe"
rm -f "$prefix"/drive_c/windows/Fonts/line-desktop-thai-*.ttf
if [[ $thai_files ]]; then
  ln -s "$thai_files"/*.ttf "$prefix/drive_c/windows/Fonts/"
fi
apply_settings

exec {lock}>&-
cd "$prefix/$line/bin/current"

start() {
  LD_PRELOAD=$no_shadow${LD_PRELOAD:+:$LD_PRELOAD} wine LINE.exe "$@"
}

# Already running, and followed by the start that did it: only show it.
exec 9>"$prefix.running"
if ! flock --nonblock 9; then
  start "$@"
  exit
fi

# Follow the desktop's theme for as long as anything runs in the prefix. Again
# Wine is not to hold the lock.
{
  exec {changes}< <(exec gdbus monitor "${portal[@]}" 2>/dev/null)
  monitor=$!
  # Also when this is killed, as by closing its terminal
  trap 'kill "$monitor" 2>/dev/null || true' EXIT
  apply_theme
  while read -r change; do
    if [[ $change == *SettingChanged*"'color-scheme'"* ]]; then apply_theme; fi
  done <&"$changes" &
  exec {changes}<&-

  status=0
  start "$@" || status=$?
  wineserver --wait
} 9>&-
exit "$status"
