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
in `flake.nix`). Of the versions that Nixpkgs has had, it is the only one tried
with which LINE gets past the login, minimises and restores. Tried on 2026-12-25
with LINE 9.14.0, in KWin 6.8.4 with Xwayland, at LINE's login window:

| Wine      | Login   | Failed restores, of 40 | White edge | Black once restored |
| --------- | ------- | ---------------------- | ---------- | ------------------- |
| 10.0      | Ends    | 0                      | No         | Sometimes           |
| 10.7      | Ends\*  | 0                      | No         | No                  |
| 10.12     | Ends\*  | 0                      | No         | Mostly              |
| 10.14     | Ends\*  | 0                      | No         | Mostly              |
| **10.15** | Works   | 0                      | Sometimes  | Mostly              |
| 10.17     | -       | LINE does not start    | -          | -                   |
| 10.18     | Works\* | LINE does not minimise | No         | -                   |
| 10.20     | Works\* | 6                      | No         | Mostly              |
| 11.0      | Works   | 10 to 13               | Yes        | Mostly              |
| 11.5      | Works\* | 10                     | Yes        | Mostly              |
| 11.12     | Works\* | 12                     | Yes        | Sometimes           |
| 11.18     | Works\* | 13                     | Yes        | Not measurable      |
| 11.23     | Works\* | 19                     | Yes        | Not measurable      |

\* Not tried, but told from whether that Wine has what LINE asks for.

- Login: once logged in, LINE asks for
  `Windows.Media.Transcoding.MediaTranscoder` and ends without it. Wine has it
  since 10.15.
- Failed restores: LINE comes back from the taskbar and is minimised again
  within 10 ms, as if the click did nothing. This looks like
  [Wine bug 61030](https://bugs.winehq.org/show_bug.cgi?id=61030). The setting
  `UseTakeFocus=N` makes it worse (20 of 40 with 11.0).
- White edge: when maximised, 4 pixels of Wine's own window frame show at the
  left and top, and as much of LINE is cut off at the right and bottom, until
  another window is first clicked. It is related to
  [Wine bug 24373](https://bugs.winehq.org/show_bug.cgi?id=24373). No setting of
  Wine's was found to help, and a KWin rule against title bars cuts off the top
  of LINE instead. With 10.15 the login window showed it at the left in 2 of 12
  tries, and at times after a restore; the main window has not so far. The other
  versions with a "No", except 10.0, were maximised only once or twice, so they
  may do the same.
- Black once restored: the maximised login window comes back black and stays so.
  LINE's main window flashes black with 10.15, probably for the same reason, and
  then draws itself. `QSG_RENDER_LOOP=basic` and `QT_QUICK_BACKEND=software` do
  not help.
- With all of these, up to 11.23, LINE's media player ends as it starts, as
  Wine's `msvcp140_2.dll` lacks `__std_smf_cyl_bessel_i`.

Patching Wine would mean compiling all of it.

Direct3D windows, such as LINE's profile popup, are all black with 10.15, though
not with 10.0 or 11.0. Two settings work around that:

- `QSG_RHI_BACKEND=opengl` has LINE's Qt use OpenGL itself for its popups.
- `renderer=vulkan` has Wine draw the remaining Direct3D with Vulkan instead of
  OpenGL. It alone is not enough: the popup then shows, but with black text
  where it should be white. Small Qt programs do not show that.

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
