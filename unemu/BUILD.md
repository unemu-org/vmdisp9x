# Building the unemu driver files

`unemu/build.sh` builds the eight display driver files of the VMDisp9x 2D
package from this tree and checks them against these SHA-256 values:

| File | Size | SHA-256 |
|---|---|---|
| `boxvmini.drv` | 15408 | `3010d261ac953f989d472b7243d9badf9d5fc5ebfbdd1d26baf98475bc36fad3` |
| `boxvmini.vxd` | 21063 | `3cf59d32a9fa5fc0a191277acc10a493f1498c39b44b5bc9d503d3d87bb72f0e` |
| `qemumini.drv` | 15408 | `8ac5c50d35d32782d0e43570f2755669520c1c832360a45b19483089c949fd39` |
| `qemumini.vxd` | 21123 | `2085c51753ecd1c6a080408f4013e09ccdb1ec1d46a985871c3b57321b1e9b61` |
| `vesamini.drv` | 15488 | `7b543d8118e4b86d7a48c7626f741c96ab97778710f09b52c5100569ff92f4d3` |
| `vesamini.vxd` | 26403 | `76d7bef32d526c2e1ff47aea3be44d6fad457672a4c35b6bd3d477aab8b418b4` |
| `vmwsmini.drv` | 15468 | `b18cad01c76b2d4b9284306beb0713a4e3e0b06163bb96122e4c71702b01ca29` |
| `vmwsmini.vxd` | 42679 | `a36bbc55d099c30afb4971fcfef377168dd5e4282b2921e459b47111b11db6ec` |

`vesamini.vxd` carries the fixes of `README.unemu.md`. `boxvmini.vxd`,
`qemumini.vxd` and `vmwsmini.vxd` differ from an unchanged build only by the
`Install_IO_Handler` wrapper, which now returns its result; the four `.drv`
files are this toolchain's build of unchanged upstream source.

To rebuild, from the top of the tree (with the `fixlink` submodule checked
out):

    nix-shell unemu/toolchain.nix --run 'bash unemu/build.sh <output directory>'

`unemu/toolchain.nix` pins Open Watcom v2 (nixpkgs `open-watcom-v2`
0-unstable-2025-05-07, from nixpkgs
`62e0f05ede1da0d54515d4ea8ce9c733f12d9f08`) and perl; the host C compiler
that builds the `fixlink` tool comes from the same shell. The script builds
in a clean copy of the tree: in a git checkout it copies only the tracked
files, as they are in the working tree, and it deletes any build products
from the copy, never from the tree. It adapts only the copy's makefile to a
non-Windows host: object files are named `.obj` explicitly and the include
paths use forward slashes, as upstream's later makefile does. The compiler
flags are unchanged. The Open Watcom resource compiler stamps the build time
into each `.drv` version resource (`dwFileDateLS`); the script replaces it
with `SOURCE_DATE_EPOCH`. With
that, independent builds are byte-identical.

The published files were built on macOS arm64. Upstream's release
`1.2025.0.119b` was built with another Open Watcom on Windows and is not
reproduced byte for byte: the unchanged upstream tree built here gives the
same exports, segments and data sizes, but different code bytes (the VxD
code objects are 20h bytes longer here, the `.drv` code segments 7Ch bytes
shorter).

## Release assets

`unemu/dist.sh` makes every asset of a release from a clean checkout of
the tagged commit, after `unemu/build.sh`:

    nix-shell unemu/toolchain.nix --run 'bash unemu/build.sh out'
    nix-shell unemu/toolchain.nix --run 'bash unemu/dist.sh out dist'

It downloads upstream's `vmdisp9x-1.2025.0.119b-driver-2d.zip` (release
`v1.2025.0.119`, SHA-256 `e0d698a6…11fb23`) and refuses any other bytes,
replaces `vesamini.vxd` with the one `unemu/build.sh` built, adds
`unemu/package-note.txt` as `unemu.txt`, and writes:

| Asset | What it is |
|---|---|
| `vmdisp9x-<version>-driver-2d.zip` | the 18 package files, upstream's names |
| `vmdisp9x-<version>-driver-2d-dos.zip` | the same 18 files, same bytes, upper-case 8.3 names, for FAT disk images |
| `vmdisp9x-<version>-src.tar` | the complete source of every file in the package |
| `vesamini.vxd` | the replaced driver on its own |
| `SHA256SUMS` | SHA-256 of the four files above |

Both zips list their members in name order with the time
`SOURCE_DATE_EPOCH`, the MS-DOS
archive attribute, and deflate level 9 from the pinned Python's zlib.

The source tar holds this tree at the tagged commit under `vmdisp9x/`,
and the vmhal9x tree that builds `vmhal9x.dll`, `vmhal486.dll`,
`vmdisp9x.dll`, `tray3d.exe` and `vesamode.exe` under `vmhal9x/`: commit
`b63c7a0d059faf7426a72482d42219e8583efe01`, whose commit count (98) is
their FileVersion 4.8.2025.98. Each tree carries its submodules (`fixlink`;
for vmhal9x also `nocrt` and `regex`, from regex-nocrt) at the commits its
gitlinks pin. `SOURCES.txt` at the top lists every repository and commit.
The script fetches the commits into a scratch repository, assembles one
git tree from them with `git read-tree --prefix`, commits that tree with
fixed author, committer, date (`SOURCE_DATE_EPOCH`) and message, and writes
the tar with `git archive`. The tar therefore depends only on the source
commits and the pinned git, and a second run gives the same bytes.

## SOURCE_DATE_EPOCH

Both scripts default `SOURCE_DATE_EPOCH` to 1796342400
(2026-12-04T00:00:00Z) when it is unset, but the nix shell of
`unemu/toolchain.nix` sets it to 315532800 (1980-01-01T00:00:00Z), as every
nixpkgs shell does. The published files were made in that shell, so the
`.drv` version resources, the zip member times and the source tar's
commit date are 1980-01-01. Run outside the shell, or with another value,
and those bytes differ.
