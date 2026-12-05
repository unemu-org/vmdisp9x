#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Make the release assets of this unemu build from a clean git checkout:
#     nix-shell unemu/toolchain.nix --run 'bash unemu/build.sh <driver dir>'
#     nix-shell unemu/toolchain.nix --run 'bash unemu/dist.sh <driver dir> <output dir>'
# <driver dir> holds the eight driver files unemu/build.sh built; each must
# match unemu/build.sh's EXPECTED hash. The script downloads upstream's 2D
# package and the vmhal9x sources by exact hash and commit, and writes into
# <output dir>:
#   vmdisp9x-<version>-driver-2d.zip      upstream's package, the eight driver
#                                         files (.drv, .vxd) replaced by this
#                                         tree's builds, unemu.txt added
#   vmdisp9x-<version>-driver-2d-dos.zip  the same 18 files, same bytes, with
#                                         upper-case 8.3 member names
#   vmdisp9x-<version>-src.tar            the source of every file in the
#                                         package, less two files that cannot
#                                         be redistributed (see SOURCES.txt)
#   vesamini.vxd                          the Bochs DISPI fix on its own
#   SHA256SUMS
# With the pinned toolchain every output is byte-identical between runs.
# See unemu/BUILD.md.
set -euo pipefail
export LC_ALL=C TZ=UTC

VERSION=1.2025.0.119-unemu5
DRIVERS="${1:?usage: unemu/dist.sh <driver dir> <output dir>}"
OUT_DIR="${2:?usage: unemu/dist.sh <driver dir> <output dir>}"

UPSTREAM_ZIP_URL=https://github.com/JHRobotics/vmdisp9x/releases/download/v1.2025.0.119/vmdisp9x-1.2025.0.119b-driver-2d.zip
UPSTREAM_ZIP_SHA256=e0d698a6089347a6a619ed439c092f247392fbafac6b342f4651c1380911fb23
DRIVER_FILES="boxvmini.drv boxvmini.vxd qemumini.drv qemumini.vxd vesamini.drv vesamini.vxd vmwsmini.drv vmwsmini.vxd"
# vmhal9x builds vmhal9x.dll, vmhal486.dll, vmdisp9x.dll, tray3d.exe and
# vesamode.exe of the package; FileVersion 4.8.2025.98 is the commit count of
# this commit (its makefile's VERSION_BUILD).
VMHAL9X_URL=https://github.com/JHRobotics/vmhal9x
VMHAL9X_COMMIT=b63c7a0d059faf7426a72482d42219e8583efe01
FIXLINK_URL=https://github.com/JHRobotics/fixlink
NOCRT_URL=https://github.com/JHRobotics/nocrt
REGEX_URL=https://github.com/JHRobotics/regex-nocrt
SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1796342400}"

if command -v sha256sum >/dev/null 2>&1; then
	SHA256=(sha256sum)
else
	SHA256=(shasum -a 256)
fi
check_sha256() { # file expected
	local got
	got="$("${SHA256[@]}" "$1" | cut -d' ' -f1)"
	[ "$got" = "$2" ] || { echo "$1: SHA-256 $got, expected $2" >&2; exit 1; }
}

TOP="$(pwd)"
[ -f "$TOP/unemu/dist.sh" ] && git -C "$TOP" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
	echo "run from the top of a git checkout of this tree" >&2
	exit 1
}
git -C "$TOP" diff --quiet HEAD -- || { echo "the checkout has uncommitted changes" >&2; exit 1; }
FORK_COMMIT="$(git -C "$TOP" rev-parse HEAD)"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Snapshot the driver files first and check the copies: they must be the
# ones unemu/build.sh of this commit expects. Both zips and the standalone
# vesamini.vxd are made from this checked snapshot only, so a later change
# in <driver dir> cannot reach any asset.
mkdir "$WORK/drivers"
for name in $DRIVER_FILES; do
	cp "$DRIVERS/$name" "$WORK/drivers/$name"
	expected="$(awk -v n="$name" '$1 == n && $2 ~ /^[0-9a-f]{64}$/ {print $2}' "$TOP/unemu/build.sh")"
	[ -n "$expected" ] || { echo "no expected hash for $name in unemu/build.sh" >&2; exit 1; }
	check_sha256 "$WORK/drivers/$name" "$expected"
done

# The package: upstream's files, the eight driver files replaced, unemu.txt
# added.
curl -fsSL -o "$WORK/upstream.zip" "$UPSTREAM_ZIP_URL"
check_sha256 "$WORK/upstream.zip" "$UPSTREAM_ZIP_SHA256"
mkdir "$WORK/pkg"
python3 -I - "$WORK/upstream.zip" "$WORK/pkg" <<'EOF'
import sys, zipfile, os
with zipfile.ZipFile(sys.argv[1]) as z:
    for info in z.infolist():
        name = info.filename
        if info.is_dir() or "/" in name or name.startswith("."):
            sys.exit(f"unexpected member {name!r} in upstream's package")
        with open(os.path.join(sys.argv[2], name), "wb") as f:
            f.write(z.read(info))
EOF
for name in $DRIVER_FILES; do
	[ -f "$WORK/pkg/$name" ] || { echo "upstream's package has no $name" >&2; exit 1; }
	cp "$WORK/drivers/$name" "$WORK/pkg/$name"
done
cp "$TOP/unemu/package-note.txt" "$WORK/pkg/unemu.txt"

# Both zips store members in name order with fixed times and attributes,
# deflated at level 9 by the pinned Python's zlib.
python3 -I - "$WORK/pkg" "$OUT_DIR/vmdisp9x-$VERSION-driver-2d.zip" \
	"$OUT_DIR/vmdisp9x-$VERSION-driver-2d-dos.zip" "$SOURCE_DATE_EPOCH" <<'EOF'
import sys, os, time, zipfile
src, plain, dos, epoch = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
stamp = time.gmtime(epoch)[:6]
names = sorted(os.listdir(src))
for path, upper in ((plain, False), (dos, True)):
    with zipfile.ZipFile(path, "w") as z:
        for name in names:
            member = name.upper() if upper else name
            stem, _, ext = member.partition(".")
            if upper and (len(stem) > 8 or len(ext) > 3 or "." in ext):
                sys.exit(f"{name!r} is not an 8.3 name")
            info = zipfile.ZipInfo(member, date_time=stamp)
            info.create_system = 0
            info.external_attr = 0x20  # MS-DOS archive attribute
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(os.path.join(src, name), "rb") as f:
                z.writestr(info, f.read(), compresslevel=9)
EOF
cp "$WORK/drivers/vesamini.vxd" "$OUT_DIR/vesamini.vxd"

# The source: this tree and vmhal9x, each with its submodules, assembled into
# one git tree in a scratch repository and written by git archive from a
# commit with fixed metadata, so the tar bytes depend only on the sources.
export GIT_DIR="$WORK/src.git"
git init -q --bare "$GIT_DIR"
# read-tree --prefix wants a work tree; nothing is ever checked out into it.
export GIT_WORK_TREE="$WORK/empty"
mkdir "$GIT_WORK_TREE"
git fetch -q "$TOP" "$FORK_COMMIT"
git fetch -q "$VMHAL9X_URL" "$VMHAL9X_COMMIT"
FORK_FIXLINK="$(git rev-parse "$FORK_COMMIT:fixlink")"
HAL_FIXLINK="$(git rev-parse "$VMHAL9X_COMMIT:fixlink")"
HAL_NOCRT="$(git rev-parse "$VMHAL9X_COMMIT:nocrt")"
HAL_REGEX="$(git rev-parse "$VMHAL9X_COMMIT:regex")"
git fetch -q "$FIXLINK_URL" "$FORK_FIXLINK" "$HAL_FIXLINK"
git fetch -q "$NOCRT_URL" "$HAL_NOCRT"
git fetch -q "$REGEX_URL" "$HAL_REGEX"

export GIT_INDEX_FILE="$WORK/index"
git read-tree --empty
git read-tree --prefix=vmdisp9x/ "$FORK_COMMIT^{tree}"
git update-index --force-remove vmdisp9x/fixlink
git read-tree --prefix=vmdisp9x/fixlink/ "$FORK_FIXLINK^{tree}"
git read-tree --prefix=vmhal9x/ "$VMHAL9X_COMMIT^{tree}"
git update-index --force-remove vmhal9x/fixlink vmhal9x/nocrt vmhal9x/regex
git read-tree --prefix=vmhal9x/fixlink/ "$HAL_FIXLINK^{tree}"
git read-tree --prefix=vmhal9x/nocrt/ "$HAL_NOCRT^{tree}"
git read-tree --prefix=vmhal9x/regex/ "$HAL_REGEX^{tree}"
# Two files of the sources cannot be redistributed in an open set:
# d3dhal_ddk.h is Microsoft's DDK header with no licence grant, and
# exrex.py is regex-nocrt's AGPL test script, used by no build.
LEFT_OUT="vmhal9x/d3dhal_ddk.h vmhal9x/regex/scripts/exrex.py"
for path in $LEFT_OUT; do
	git ls-files --error-unmatch "$path" >/dev/null
	git update-index --force-remove "$path"
done
cat >"$WORK/SOURCES.txt" <<EOF
VMDisp9x $VERSION: source of the driver package

vmdisp9x/          https://github.com/unemu-org/vmdisp9x $FORK_COMMIT
                   builds boxvmini, qemumini, vesamini and vmwsmini (.drv, .vxd)
vmdisp9x/fixlink/  $FIXLINK_URL $FORK_FIXLINK
vmhal9x/           $VMHAL9X_URL $VMHAL9X_COMMIT
                   builds vmhal9x.dll, vmhal486.dll, vmdisp9x.dll, tray3d.exe
                   and vesamode.exe (FileVersion 4.8.2025.98)
vmhal9x/fixlink/   $FIXLINK_URL $HAL_FIXLINK
vmhal9x/nocrt/     $NOCRT_URL $HAL_NOCRT
vmhal9x/regex/     $REGEX_URL $HAL_REGEX

Left out, because they cannot be redistributed in an open set:
vmhal9x/d3dhal_ddk.h  Microsoft's d3dhal.h from the Windows 98 DDK
                      ("All Rights Reserved", no licence grant). The
                      vmhal9x build needs it; take it from that DDK.
vmhal9x/regex/scripts/exrex.py
                      regex-nocrt's test script, AGPL-3.0-or-later.
                      No build uses it.

The documentation files of the package (license.txt, readme.txt,
version.txt, vmdisp9x.inf) are upstream's release files, made from the
vmdisp9x tree but not the same bytes. All four have CRLF line ends.
license.txt is LICENSE; readme.txt and version.txt are written by
upstream's release; vmdisp9x.inf has DriverVer filled in and its vmhal9x
lines enabled.
unemu.txt is vmdisp9x/unemu/package-note.txt. Licences: see
vmdisp9x/README.unemu.md, section "Licences".
EOF
git update-index --add --cacheinfo "100644,$(git hash-object -w "$WORK/SOURCES.txt"),SOURCES.txt"
TREE="$(git write-tree)"
STAMP="$SOURCE_DATE_EPOCH +0000"
COMMIT="$(GIT_AUTHOR_NAME=unemu GIT_AUTHOR_EMAIL=unemu GIT_AUTHOR_DATE="$STAMP" \
	GIT_COMMITTER_NAME=unemu GIT_COMMITTER_EMAIL=unemu GIT_COMMITTER_DATE="$STAMP" \
	git commit-tree "$TREE" -m "VMDisp9x $VERSION source")"
git archive --format=tar --prefix="vmdisp9x-$VERSION-src/" -o "$OUT_DIR/vmdisp9x-$VERSION-src.tar" "$COMMIT"

cd "$OUT_DIR"
"${SHA256[@]}" "vmdisp9x-$VERSION-driver-2d.zip" "vmdisp9x-$VERSION-driver-2d-dos.zip" \
	"vmdisp9x-$VERSION-src.tar" vesamini.vxd >SHA256SUMS
cat SHA256SUMS
