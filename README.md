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
    acceptTerms = true; # you have read and agree to LINE's terms, see below
    patchQt = true; # even letter spacing; off unless set, see below
  };
}
```

LINE's "System setting" for light or dark follows the desktop's, also while it
runs. Thai and Chinese are in the sans-serif fonts that fontconfig prefers for
them, so those have to be installed. Variable fonts are fine: LINE cannot pick a
weight from one, so it gets the regular and bold ones as files of their own.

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

To only try it, once you agree to the terms below:

```sh
NIXPKGS_ALLOW_UNFREE=1 nix run --impure github:krtchnt/line-desktop-nix#line-desktop
```

## LINE's terms

LINE's own installer first asks for agreement to the
[LY Corporation Common Terms of Use](https://terms.line.me/line_terms?lang=en).
This downloads LINE from the same server without that installer, so
`acceptTerms` asks instead. LINE is also unfree, which `nixpkgs.config` has to
allow, with `allowUnfree` or for `line-desktop` alone.

Neither makes this supported by LINE. `patchQt` moreover changes one of LINE's
files.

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

Wine is fixed at 11.0, from an unstable NixOS of December 2026 (`nixpkgs-wine`
in `flake.nix`), with `wine.patch`. No version that Nixpkgs has had does
without: as they are, on 2026-12-25 with LINE 9.14.0, in KWin 6.8.4 with
Xwayland, at LINE's login window:

| Wine              | Login   | Failed restores, of 40 | White edge | Black once restored |
| ----------------- | ------- | ---------------------- | ---------- | ------------------- |
| 10.0              | Ends    | 0                      | No         | Sometimes           |
| 10.7              | Ends\*  | 0                      | No         | No                  |
| 10.12             | Ends\*  | 0                      | No         | Mostly              |
| 10.14             | Ends\*  | 0                      | No         | Mostly              |
| 10.15             | Works   | 0                      | Sometimes  | Mostly              |
| 10.17             | -       | LINE does not start    | -          | -                   |
| 10.18             | Works\* | LINE does not minimise | No         | -                   |
| 10.20             | Works\* | 6                      | No         | Mostly              |
| 11.0              | Works   | 10 to 13               | Yes        | Mostly              |
| **11.0, patched** | Works   | 0 of 120               | See below  | No                  |
| 11.5              | Works\* | 10                     | Yes        | Mostly              |
| 11.12             | Works\* | 12                     | Yes        | Sometimes           |
| 11.18             | Works\* | 13                     | Yes        | Not measurable      |
| 11.23             | Works\* | 19                     | Yes        | Not measurable      |

\* Not tried, but told from whether that Wine has what LINE asks for.

- Login: once logged in, LINE asks for
  `Windows.Media.Transcoding.MediaTranscoder` and ends without it. Wine has it
  since 10.15.
- Failed restores: LINE comes back from the taskbar and is minimised again
  within 10 ms, as if the click did nothing. LINE moves its window while it is
  being restored, which Wine takes for a request to minimise it again. This
  looks like [Wine bug 61030](https://bugs.winehq.org/show_bug.cgi?id=61030).
  The patch fixes it, and the same the other way around: a maximised LINE was
  minimised from the taskbar without the desktop's animation.
- White edge: when maximised, 4 pixels show at the left and top until another
  window is first clicked. Windows puts the frame of a maximised window outside
  of the screen, and LINE trims it off. Without the desktop's title bar
  (`Decorated=N`, below) Wine took that frame for visible, and let the window
  manager move it back in. LINE also moves its maximised window to the corner of
  the screen, with all of that frame at the right and bottom, so the patch goes
  by where LINE has its content; otherwise the edge shows there. It is related
  to [Wine bug 24373](https://bugs.winehq.org/show_bug.cgi?id=24373). The patch
  fixes it for LINE's main window. The login window, which the table is about,
  has a fixed size and cannot be maximised by hand; when forced to, it still has
  the edge. So that column says little about the main window: with 10.15 that
  showed none.
- Black once restored: Wine drops the picture of a window that is minimised, so
  it comes back black until LINE has drawn itself again. The main window shows
  that as a flash, the maximised login window stayed black with some versions.
  The patch keeps the last picture. `QSG_RENDER_LOOP=basic` and
  `QT_QUICK_BACKEND=software` do not help.
- With all of these, up to 11.23, LINE's media player ends as it starts, as
  Wine's `msvcp140_2.dll` lacks `__std_smf_cyl_bessel_i`.

Only the two libraries that the patch changes are compiled, and put into a copy
of the Wine that Nixpkgs has already built (`wine.nix`). That takes about a
minute, after downloading what Wine is compiled with.

Direct3D windows, such as LINE's profile popup, are all black with 10.15, though
not with 10.0 or 11.0. There, `QSG_RHI_BACKEND=opengl` along with Wine's setting
`renderer=vulkan` worked around it.

Wine's glibc is replaced by the one of `nixpkgs`, without compiling, as the
graphics drivers of a newer system do not load with an older one.

The price is that this Wine gets no more fixes. To move to a newer one, adapt
the patch and repeat the above with LINE itself, logged in. `nix flake check`
has no window manager, graphics driver or login, so it notices none of this.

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
