# What this repository adds to the formatting devshell provides (mdformat,
# nixfmt, shfmt for .envrc, taplo).
{
  programs = {
    clang-format.enable = true;
    # The README's table, which mdformat would flatten without it
    mdformat.plugins = ps: [ ps.mdformat-gfm ];
    ruff-format.enable = true;
    shellcheck.enable = true;
    shfmt.enable = true;
  };
  settings.formatter.shellcheck.excludes = [ ".envrc" ];
}
