# Wine with ./wine.patch, without compiling all of it: only the two libraries
# that the patch changes are, and put into a copy of the one already built.
{
  wineWow64Packages,
}:
let
  prebuilt = wineWow64Packages.stable;
  libraries = [
    "win32u"
    "winex11.drv"
  ];
in
prebuilt.overrideAttrs (old: {
  patches = old.patches ++ [ ./wine.patch ];

  buildFlags = map (library: "dlls/${library}/all") libraries;

  installPhase = ''
    runHook preInstall

    cp --recursive --no-target-directory ${prebuilt} $out
    chmod --recursive u+w $out
    # Of the same length, so this can be done in programs too
    grep --recursive --files-with-matches --null --fixed-strings ${baseNameOf prebuilt} $out |
      xargs --null sed --in-place "s|${baseNameOf prebuilt}|$(basename $out)|g"
    for library in ${toString libraries}; do
      install --mode=755 --target-directory=$out/lib/wine/x86_64-unix dlls/$library/*.so
    done

    runHook postInstall
  '';

  # What its own would do is done in the copy
  postInstall = "";

  disallowedReferences = [ prebuilt ];
})
