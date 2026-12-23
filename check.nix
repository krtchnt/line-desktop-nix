# LINE started for real, without a network or a screen: it has to put up its
# login window and tray icon, from a first setup that was cut short as well as a second time,
# and starting it while it runs has to come back rather than hang.
{
  runCommand,
  line-desktop,
  xprop,
  xvfb-run,
  xwininfo,
}:
runCommand "line-desktop-starts"
  {
    nativeBuildInputs = [
      line-desktop
      line-desktop.wine
      xprop
      xvfb-run
      xwininfo
    ];
  }
  ''
    export HOME=$PWD/home
    mkdir home
    prefix=$HOME/.local/share/line-desktop

    timeout --signal=KILL 2 line-desktop || true
    [[ -e $prefix.new && ! -e $prefix ]]
    WINEPREFIX=$prefix.new wineserver --kill || true

    cat >starts.sh <<'EOF'
    set -e
    line-desktop &
    # Of line.exe's own: its launcher, which shows any error, has a LINE too
    for _ in {1..90}; do
      sleep 1
      windows=$(xwininfo -root -tree)
      if grep '"LINE": ("line.exe"' <<<"$windows" &&
        grep '"QTrayIconMessageWindow": ("line.exe"' <<<"$windows"; then
        # Of its windows only the shadow has no name and is transient
        for window in $(grep '(has no name): ("line.exe"' <<<"$windows" | awk '{ print $1 }'); do
          if xprop -id "$window" WM_TRANSIENT_FOR | grep 'window id' &&
            xwininfo -id "$window" | grep IsViewable; then
            echo "LINE's shadow is shown" >&2
            exit 1
          fi
        done
        # LINE itself fails when it already runs; 124 is the timeout
        timeout 30 line-desktop || [[ $? -ne 124 ]]
        WINEPREFIX=$1 wineserver --kill
        exit 0
      fi
    done
    echo "LINE's window did not appear" >&2
    exit 1
    EOF
    for run in first second; do
      echo "$run start"
      xvfb-run --auto-servernum bash starts.sh "$prefix"
    done
    touch $out
  ''
