#!/usr/bin/env bash
# Start LINE under Wine, first making its Wine prefix where there is none.
# package.nix sets client, no_shadow, set_theme, split_font, version and
# wine_path ahead of this.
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

# Qt would draw the likes of the profile popup with Direct3D, which this Wine shows
# black, or with black text; see "Which Wine" in the README.
export QSG_RHI_BACKEND=opengl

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

# The scale that the desktop tells X11 programs to draw at: 96 is 100%, 120 is
# 125%. Desktops that do not say, or that scale these programs themselves, get 96.
desktop_dpi() {
  local dpi
  dpi=$(xrdb -query 2>/dev/null | awk '$1 == "Xft.dpi:" { print int($2) }') || true
  echo "$((dpi > 0 ? dpi : 96))"
}

# LINE's font has neither Thai nor Chinese. Of fonts that do, Qt would take just any,
# serif or not, so look up which one fontconfig prefers. Neither Wine (11.23 too)
# nor this Qt knows the weights within a variable font, as Noto is in Nixpkgs, and
# would draw all text in its default one, which is Thin for Chinese. So LINE gets
# them as separate files, under a name that keeps them apart from the original.
#
# choose_font LANGUAGE NAME: sets $font to the family for it, or to nothing.
choose_font() {
  local language=$1 name="LINE Desktop $2" fonts=$WINEPREFIX/drive_c/windows/Fonts
  local files=line-desktop-${2,,} chosen=$WINEPREFIX/line-desktop.font-${2,,}
  local file index
  font=
  IFS='|' read -r font index file < <(
    fc-match --sort --format '%{family[0]}|%{index}|%{file}|%{lang}\n' "sans-serif:lang=$language" |
      awk -F '|' -v "language=$language" \
        '!found && $0 "|" ~ "[|]" language "[|]" { print $1 "|" $2 "|" $3; found = 1 }'
  ) || return 0

  file=$(realpath "$file")
  if [[ ! -e $chosen || $(<"$chosen") != "$split_font $index $file" ]]; then
    rm -f "$fonts/$files"-*.ttf
    "$split_font" "$file" $((index & 0xffff)) "$name" "$fonts" ||
      echo "line-desktop: cannot split $file, so its weights may be wrong" >&2
    echo "$split_font $index $file" >"$chosen"
  fi
  if [[ -e $fonts/$files-Bold.ttf ]]; then font=$name; fi
}

# What LINE's installer would put in the registry: LINE reads where it is from
# there, and refuses to start without. Also the scale, and the fonts for
# Thai and Chinese: where LINE's own lacks a letter, Qt tries PMingLiU and then
# Arial Unicode MS before any other.
# LINE draws its own title bars, but leaves a margin around itself when maximised,
# which Wine takes for wanting one from the window manager too, on top of its own.
settings() {
  local bin="C:\\\\users\\\\$user\\\\AppData\\\\Local\\\\LINE\\\\bin"
  cat <<EOF
Windows Registry Editor Version 5.00

[HKEY_CURRENT_USER\\Software\\LINE Corporation\\LINE]
"InstallDir"="$bin\\\\current"
"LauncherPath"="$bin\\\\LineLauncher.exe"
"NewVersionCandidate"="$version"

[HKEY_CURRENT_USER\\Control Panel\\Desktop]
"LogPixels"=dword:$(printf %08x "$(desktop_dpi)")

[HKEY_CURRENT_USER\\Software\\Wine\\X11 Driver]
"Decorated"="N"

[HKEY_CURRENT_USER\\Software\\Wine\\Direct3D]
"renderer"="vulkan"

[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]
"PMingLiU"=${cjk_font:+\"}${cjk_font:--}${cjk_font:+\"}
"Arial Unicode MS"=${thai_font:+\"}${thai_font:--}${thai_font:+\"}

[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts]
"LINE Desktop CJK Regular (TrueType)"="line-desktop-cjk-Regular.ttf"
"LINE Desktop CJK Bold (TrueType)"="line-desktop-cjk-Bold.ttf"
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
  echo "$wine_path" >"$prefix.new/line-desktop.wine"
  mv -T "$prefix.new" "$prefix"
fi

export WINEPREFIX=$prefix

# Wine keeps copies of its own files in the prefix. It would renew them when it
# changes, but goes by the date of a file, which is the same for all in the Nix store.
if [[ ! -e $prefix/line-desktop.wine || $(<"$prefix/line-desktop.wine") != "$wine_path" ]]; then
  echo "line-desktop: updating $prefix to another Wine" >&2
  if ! DISPLAY='' WAYLAND_DISPLAY='' wineboot --update >&2 {lock}>&-; then
    echo "line-desktop: that failed; if LINE is still running, quit it first" >&2
    exit 1
  fi
  wineserver --wait
  echo "$wine_path" >"$prefix/line-desktop.wine"
fi

# LINE itself stays in the Nix store; only what it writes is in the prefix. It
# insists on being able to write to bin, which therefore is a real folder.
mkdir -p "$prefix/$line/bin"
ln -sfn "$client" "$prefix/$line/bin/current"
ln -sfn current/LineLauncher.exe "$prefix/$line/bin/LineLauncher.exe"
choose_font th Thai
thai_font=$font
choose_font zh-tw CJK
cjk_font=$font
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
