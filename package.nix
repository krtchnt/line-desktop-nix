{
  lib,
  stdenvNoCC,
  coreutils,
  copyDesktopItems,
  diffutils,
  fetchzip,
  glib,
  icoutils,
  libx11,
  makeDesktopItem,
  pkgsCross,
  util-linux,
  wineWow64Packages,
  noto-fonts,
  python3,
  runCommand,
  runCommandCC,
  writeShellApplication,
  xxd,
  # Wine's own, for a screen at 100%; 120 is 125%, 144 is 150%
  dpi ? 96,
  # Change LINE's copy of Qt so that letters are spaced evenly
  patchQt ? false,
  # The family of an installed font for Thai, instead of the one brought along
  thaiFont ? null,
}:
let
  # LINE is 64-bit and its launcher 32-bit; the plain `wine` runs only the latter.
  wine = wineWow64Packages.stable;

  # The newest 9.x found. LINE 26 (26.7 tried) checks the signatures of the
  # Windows libraries it loads and refuses Wine's, which have none. LINE 9.1.2,
  # the last 32-bit one, starts but gets no login from LINE's servers. Both
  # tried on 2026-12-24.
  version = "9.14.0.3764";

  published = fetchzip {
    name = "line-desktop-published-${version}";
    url = "https://desktop.line-scdn.net/win/bin/real/${version}/LINE.zip";
    hash = "sha256-5X57lS9Pj0JAlMGXij/F6yR/oz7J93Yz8LCaVNlNdCk=";
    stripRoot = false;
  };

  # Qt for Windows rounds the width of every letter to whole pixels, which leaves
  # gaps within words. That default, HintFull, has no setting: it is the 3 in
  # `mov edx, 3` of QFontEngineFT::create, and is made the 0 of HintNone, as Qt
  # has it elsewhere. Qt is under the LGPL.
  patch = ''
    cd $out
    if [[ $(xxd -s 0x448a2a -l 4 -p ${published}/Qt6Gui.dll) != 03000000 ]]; then
      echo "Qt6Gui.dll is not the one this was made for" >&2
      exit 1
    fi
    cp --remove-destination ${published}/Qt6Gui.dll .
    chmod u+w Qt6Gui.dll
    echo 448a2a: 00 | xxd -r - Qt6Gui.dll
  '';

  # LINE has Qt draw text through Windows, which in Wine squeezes the strokes of
  # small letters, Thai ones most of all, into whole pixels. Qt can do it itself.
  client = runCommand "line-desktop-client-${version}" { nativeBuildInputs = [ xxd ]; } ''
    cp --recursive --symbolic-link ${published} $out
    chmod u+w $out
    printf '[Platforms]\nWindowsArguments = fontengine=freetype\n' >$out/qt.conf
    ${lib.optionalString patchQt patch}
  '';

  # LINE's font has no Thai. Noto's has, but usually comes as one variable file
  # for all weights, of which Wine (11.23 too) and this Qt know only the regular.
  # So take the separate ones, under a name that keeps them apart from any Noto
  # installed.
  thaiFonts =
    runCommand "line-desktop-thai-fonts"
      {
        nativeBuildInputs = [ (python3.withPackages (packages: [ packages.fonttools ])) ];
      }
      ''
        mkdir $out
        for style in Regular Bold; do
          python3 - ${noto-fonts.src}/fonts/NotoSansThai/unhinted/ttf/NotoSansThai-$style.ttf \
            $out/line-desktop-thai-$style.ttf <<'EOF'
        import sys
        from fontTools.ttLib import TTFont

        font = TTFont(sys.argv[1])
        for record in font["name"].names:
            if record.nameID in (1, 3, 4, 6, 16):
                name = record.toUnicode()
                name = name.replace("Noto Sans Thai", "LINE Desktop Thai")
                record.string = name.replace("NotoSansThai", "LINEDesktopThai")
        font.save(sys.argv[2])
        EOF
        done
      '';

  noShadow = runCommandCC "line-desktop-no-shadow" { buildInputs = [ libx11 ]; } ''
    mkdir -p $out/lib
    $CC -shared -fPIC -Wall -Wextra -Werror -O2 -o $out/lib/no-shadow.so ${./no-shadow.c} -lX11
  '';

  setTheme = pkgsCross.mingw-msvcrt-x86_64.runCommandCC "line-desktop-set-theme" { } ''
    mkdir -p $out/bin
    $CC -municode -mwindows -Wall -Wextra -Werror -O2 -o $out/bin/set-theme.exe ${./set-theme.c}
  '';

  launcher = writeShellApplication {
    name = "line-desktop";
    runtimeInputs = [
      coreutils
      diffutils
      glib # gdbus
      util-linux
      wine
    ];
    text = ''
      client=${client}
      no_shadow=${noShadow}/lib/no-shadow.so
      set_theme=${setTheme}/bin/set-theme.exe
      thai_font=${lib.escapeShellArg (if thaiFont == null then "LINE Desktop Thai" else thaiFont)}
      thai_files=${lib.optionalString (thaiFont == null) thaiFonts}
      version=${version}
      dpi=${toString dpi}
    ''
    + builtins.readFile ./line-desktop.sh;
  };
in
stdenvNoCC.mkDerivation {
  pname = "line-desktop";
  inherit version;

  dontUnpack = true;

  nativeBuildInputs = [
    copyDesktopItems
    icoutils
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "line-desktop";
      desktopName = "LINE";
      genericName = "Instant Messenger";
      exec = "line-desktop";
      icon = "line-desktop";
      categories = [
        "Network"
        "InstantMessaging"
      ];
      startupWMClass = "line.exe";
    })
  ];

  installPhase = ''
    runHook preInstall

    install -D --target-directory=$out/bin ${lib.getExe launcher}

    wrestool --extract --type=14 --output=line.ico ${client}/LineLauncher.exe
    icotool --extract line.ico
    for icon in line_*.png; do
      size=''${icon##*_}
      size=''${size%%x*}
      install -D --mode=644 "$icon" \
        "$out/share/icons/hicolor/''${size}x$size/apps/line-desktop.png"
    done

    runHook postInstall
  '';

  passthru = { inherit client wine; };

  meta = {
    description = "LINE's desktop messenger for Windows, run under Wine";
    homepage = "https://line.me";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "line-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
