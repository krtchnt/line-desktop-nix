# line-desktop-nix

[![AI:W WRITE](https://img.shields.io/badge/AI-WRITE-grey?style=flat&logoSize=auto&labelColor=13171f)](https://0rwx.com)

LINE's desktop messenger for Windows, packaged with Nix to run on Linux under
Wine. LINE has no Linux version. This is not made or supported by LINE.

## Install

```nix
{
  inputs.line-desktop-nix.url = "github:krtchnt/line-desktop-nix";

  # in your Home Manager configuration
  imports = [ inputs.line-desktop-nix.homeModules.default ];
  programs.line-desktop = {
    enable = true;
    patchQt = true; # even letter spacing; off unless set, see below
  };
}
```

LINE's "System setting" for light or dark follows the desktop's, also while it
runs. Thai is in the sans-serif font that fontconfig prefers for it, so one has
to be installed.

LINE is drawn at the scale that the desktop gives X11 programs when it starts,
in the X resource `Xft.dpi`. Plasma sets it. Elsewhere, if LINE is too small,
set `xresources.properties."Xft.dpi"` in Home Manager to 96 times the scale.

Then start LINE from the menu, or with `line-desktop`. The first start takes
some seconds more, to set up Wine.

To start LINE at login, add it in the desktop's own settings for that, or in
Home Manager:

```nix
xdg.autostart = {
  enable = true;
  entries = [
    "${config.home.profileDirectory}/share/applications/line-desktop.desktop"
  ];
};
```

"Run LINE when Windows starts" in LINE does not do that: "Windows" is Wine here,
which starts only along with LINE.

To only try it: `nix run github:krtchnt/line-desktop-nix`.

Leave `nixpkgs` and `nixpkgs-wine` as this flake locks them: they are what it
was tested with.

## Which LINE

LINE is fixed at 9.14.0, downloaded from LINE's own server when Nix builds it.
As tried on 2026-12-24:

| LINE   | Under Wine 11.0                                                      |
| ------ | -------------------------------------------------------------------- |
| 9.1.2  | Starts, but gets no login: "Unable to log in at this time"           |
| 9.14.0 | Works up to the login window and its QR code                         |
| 26.7.0 | Refuses to start: Wine's libraries lack the signatures it checks for |

LINE's updater would replace 9.14.0 with 26.x within minutes, so it is kept from
running. The day LINE's servers turn 9.14.0 away as well, this stops working,
and there is no newer version to move to unless LINE or Wine changes.

## Which Wine

Wine is fixed at 10.15, from an unstable NixOS of October 2025 (`nixpkgs-wine`
in `flake.nix`). Older ones do not get past the login, and newer ones have two
faults with LINE. Tried on 2026-12-25 with LINE 9.14.0, in KWin 6.8.4 with
Xwayland, minimising and restoring its maximised window 40 times:

| Wine  | Login     | Restores that failed | White edge when maximised |
| ----- | --------- | -------------------- | ------------------------- |
| 10.0  | LINE ends | 0                    | No                        |
| 10.15 | Works     | 0                    | No                        |
| 11.0  | Works     | 10 to 13             | Yes                       |
| 11.23 | Not tried | 19                   | Yes                       |

- Login: once logged in, LINE asks for
  `Windows.Media.Transcoding.MediaTranscoder` and ends without it. Wine has it
  since 10.15.
- Failed restores: LINE comes back from the taskbar and is minimised again
  within 10 ms, as if the click did nothing. This looks like
  [Wine bug 61030](https://bugs.winehq.org/show_bug.cgi?id=61030), there since
  10.17. The setting `UseTakeFocus=N` makes it worse (20 of 40).
- White edge: 4 pixels of Wine's own window frame show at the left and top, and
  as much of LINE is cut off at the right and bottom, until another window is
  first clicked. It is related to
  [Wine bug 24373](https://bugs.winehq.org/show_bug.cgi?id=24373). No setting of
  Wine's was found to help, and a KWin rule against title bars cuts off the top
  of LINE instead. Patching Wine would mean compiling all of it.

LINE's window flashes when restored. The cause is not known.

Wine's glibc is replaced by a current one, without compiling, as the graphics
drivers of a newer system do not load with an older one.

The price is that this Wine gets no more fixes. To move to a newer one, repeat
the above with LINE itself, and log in: simple test windows show neither the
failed restores nor when the edge is gone. `nix flake check` has no window
manager, graphics driver or login, so it notices none of this.

Wine is also told not to have the desktop decorate LINE's windows
(`Decorated=N`), or a maximised LINE gets a second title bar. Windows with an
ordinary frame, such as file pickers, have Wine's own title bar because of that.

## Letter spacing

The Qt that comes with LINE rounds the width of each letter to whole pixels,
which leaves small gaps within words, most visibly in Thai. It has no setting
for that. `patchQt` changes the one byte behind it. LINE itself is left as it
is, and runs with it, but the signature of that file no longer matches. LINE
might come to object to that, so it is yours to turn on.

## What it keeps

The login, chats and Wine's files are in `~/.local/share/line-desktop`, or in
`$LINE_DESKTOP_PREFIX`. Updating this package leaves them alone. Deleting that
folder starts over, with a new login.

LINE itself is in the Nix store, and only linked from there.

When LINE does not start, `WINEDEBUG= line-desktop` shows what Wine has to say.

## Developing

```sh
direnv allow   # or: nix develop
nix flake check
```

The check starts LINE on a virtual screen, without a network, and waits for its
login window and tray icon. Logging in is not covered.
