# SPDX-License-Identifier: MIT
#
# The toolchain the published driver files were built with:
#     nix-shell unemu/toolchain.nix --run 'bash unemu/build.sh out'
# Open Watcom v2 (open-watcom-v2 0-unstable-2025-05-07, upstream
# b168de07a7c32ad82b77dd56671b6a51a11dab70) from nixpkgs
# 62e0f05ede1da0d54515d4ea8ce9c733f12d9f08, built with dosbox-staging in place
# of dosbox 0.74, which does not build on aarch64-darwin at that revision.
# Open Watcom is under the Sybase Open Watcom Public License, which nixpkgs
# lists as unfree; this file allows it for these two packages only.
let
  nixpkgs = builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/62e0f05ede1da0d54515d4ea8ce9c733f12d9f08.tar.gz";
    sha256 = "1q04m02cghivl6wvh65qpyjqv09dqm7lq5qbq3v9s6lwwfdinx14";
  };
  pkgs0 = import nixpkgs { };
  pkgs = import nixpkgs {
    config.allowUnfreePredicate =
      pkg: builtins.elem (pkgs0.lib.getName pkg) [ "open-watcom-v2" "open-watcom-v2-unwrapped" ];
  };
  watcom = pkgs.open-watcom-v2-unwrapped.override { dosbox = pkgs.dosbox-staging; };
in
pkgs.mkShell {
  packages = [ (pkgs.wrapWatcom watcom { }) pkgs.perl pkgs.python3 pkgs.git pkgs.curl ];
  WATCOM = "${watcom}";
}
