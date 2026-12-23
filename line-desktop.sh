#!/usr/bin/env bash
# Start LINE under Wine, first making its Wine prefix where there is none.
# package.nix sets client, no_shadow, version and dpi ahead of this.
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

# What LINE's installer would put in the registry. LINE reads where it is from
# there, and refuses to start without.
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
EOF
}

# Import the settings into the prefix, unless it has these very ones.
apply_settings() {
  local file=$WINEPREFIX/line-desktop.reg
  if [[ ! -e $file || $(<"$file") != "$(settings)" ]]; then
    settings >"$file.new"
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
apply_settings

exec {lock}>&-
cd "$prefix/$line/bin/current"
LD_PRELOAD=$no_shadow${LD_PRELOAD:+:$LD_PRELOAD} exec wine LINE.exe "$@"
