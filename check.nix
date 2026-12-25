# LINE started for real, without a network or a screen: it has to put up its
# login window and tray icon, from a first setup that was cut short as well as a second time,
# and starting it while it runs has to come back rather than hang.
# It also has to turn dark once the desktop, which ./check-portal.py plays, does.
{
  runCommand,
  dbus,
  imagemagick,
  line-desktop,
  makeFontsConf,
  noto-fonts,
  noto-fonts-cjk-sans,
  python3,
  xprop,
  xrdb,
  xvfb-run,
  xwininfo,
}:
runCommand "line-desktop-starts"
  {
    nativeBuildInputs = [
      dbus
      imagemagick
      line-desktop
      line-desktop.wine
      (python3.withPackages (packages: [ packages.dbus-fast ]))
      xprop
      xrdb
      xvfb-run
      xwininfo
    ];
  }
  ''
    export HOME=$PWD/home
    # Variable ones, to be split
    export FONTCONFIG_FILE=${
      makeFontsConf {
        fontDirectories = [
          (noto-fonts.override { variants = [ "Noto Sans Thai" ]; })
          noto-fonts-cjk-sans
        ];
      }
    }
    mkdir home
    prefix=$HOME/.local/share/line-desktop

    timeout --signal=KILL 2 line-desktop || true
    [[ -e $prefix.new && ! -e $prefix ]]
    WINEPREFIX=$prefix.new wineserver --kill || true

    cat >starts.sh <<'EOF'
    set -e
    python3 ${./check-portal.py} &
    portal=$!
    echo "Xft.dpi: $2" | xrdb -nocpp -merge
    line-desktop &
    # Of line.exe's own: its launcher, which shows any error, has a LINE too
    for _ in {1..90}; do
      sleep 1
      windows=$(xwininfo -root -tree)
      if grep '"LINE": ("line.exe"' <<<"$windows" &&
        grep '"QTrayIconMessageWindow": ("line.exe"' <<<"$windows"; then
        if ! grep "\"LINE\": (\"line.exe\".* $((604 * $2 / 96))x$((416 * $2 / 96))+" <<<"$windows"; then
          echo "LINE is not scaled to $2 DPI" >&2
          exit 1
        fi
        # Of its windows only the shadow has no name and is transient
        for window in $(grep '(has no name): ("line.exe"' <<<"$windows" | awk '{ print $1 }'); do
          if xprop -id "$window" WM_TRANSIENT_FOR | grep 'window id' &&
            xwininfo -id "$window" | grep IsViewable; then
            echo "LINE's shadow is shown" >&2
            exit 1
          fi
        done
        # Its logo's row, left of the logo
        is_dark() {
          [[ $(import -window root -crop 1x1+360+320 -colorspace gray -format '%[fx:mean < 0.5]' info:) == 1 ]]
        }
        is_dark && exit 1
        kill -USR1 "$portal"
        sleep 5
        if ! is_dark; then
          echo "LINE did not turn dark" >&2
          exit 1
        fi
        # LINE itself fails when it already runs; 124 is the timeout
        timeout 30 line-desktop || [[ $? -ne 124 ]]
        WINEPREFIX=$1 wineserver --kill
        kill "$portal"
        exit 0
      fi
    done
    echo "LINE's window did not appear" >&2
    exit 1
    EOF
    # A login window of 604x416 at 100% is 755x520 at 125%
    for dpi in 96 120; do
      # The second time as if another Wine had made the prefix
      if [[ -e $prefix ]]; then
        echo another >$prefix/line-desktop.wine
        rm $prefix/drive_c/windows/system32/version.dll
      fi
      echo "start at $dpi DPI"
      dbus-run-session --config-file=${dbus}/share/dbus-1/session.conf -- \
        xvfb-run --auto-servernum --server-args='-screen 0 1280x900x24 -noreset' bash starts.sh "$prefix" "$dpi"
    done
    ls $prefix/drive_c/windows/system32/version.dll
    ls $prefix/drive_c/windows/Fonts/line-desktop-{thai,cjk}-{Regular,Bold}.ttf
    grep '"PMingLiU"="LINE Desktop CJK"' $prefix/user.reg
    grep '"Arial Unicode MS"="LINE Desktop Thai"' $prefix/user.reg
    grep '"Decorated"="N"' $prefix/user.reg
    grep '"renderer"="vulkan"' $prefix/user.reg
    touch $out
  ''
