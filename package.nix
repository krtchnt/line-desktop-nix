{
  lib,
  stdenvNoCC,
  coreutils,
  copyDesktopItems,
  diffutils,
  fetchzip,
  fontconfig,
  gawk,
  glib,
  glibc,
  harfbuzz,
  icoutils,
  makeDesktopItem,
  pkgsCross,
  util-linux,
  python3Packages,
  replaceDirectDependencies,
  runCommand,
  writers,
  writeShellApplication,
  xrdb,
  xxd,
  # The Nixpkgs that Wine is from, and what is loaded into it
  winePkgs,
  # Change LINE's copy of Qt so that letters are spaced evenly
  patchQt ? false,
}:
let
  # LINE is 64-bit and its launcher 32-bit; the plain `wine` runs only the latter.
  # The system's graphics drivers want the glibc they were built with, or a newer
  # one. This changes only the path to glibc, in the Wine that is already built.
  wine = replaceDirectDependencies {
    drv = winePkgs.wineWow64Packages.unstable;
    replacements = [
      {
        oldDependency = winePkgs.glibc;
        newDependency = glibc;
      }
    ];
  };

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

  splitFont = writers.writePython3 "line-desktop-split-font" {
    libraries = [ python3Packages.fonttools ];
    doCheck = false; # ruff formats it, to longer lines than flake8 allows
  } (builtins.readFile ./split-font.py);

  # Of Wine's own Nixpkgs, as both use its libX11
  noShadow =
    winePkgs.runCommandCC "line-desktop-no-shadow" { buildInputs = [ winePkgs.xorg.libX11 ]; }
      ''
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
      fontconfig
      gawk
      glib # gdbus
      harfbuzz.dev # hb-subset
      util-linux
      wine
      xrdb
    ];
    text = ''
      client=${client}
      no_shadow=${noShadow}/lib/no-shadow.so
      set_theme=${setTheme}/bin/set-theme.exe
      split_font=${splitFont}
      version=${version}
      wine_path=${wine}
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
