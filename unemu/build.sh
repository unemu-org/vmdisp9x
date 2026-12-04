#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Rebuild the eight display driver files of the release package from this
# source tree: boxvmini, qemumini, vesamini and vmwsmini, each .drv and .vxd.
# Run from the top of the tree (a git checkout with the fixlink submodule, or
# an extracted source archive):
#     bash unemu/build.sh <output directory>
# Needs the Open Watcom v2 tools on PATH (wmake, wcc, wcc386, wasm, wlink,
# wlib, wrc) with WATCOM set, a host C compiler (HOSTCC, default cc), perl and
# a SHA-256 tool. unemu/toolchain.nix pins the toolchain the published files
# were built with: run the script inside `nix-shell unemu/toolchain.nix`.
# See unemu/BUILD.md. Set UNEMU_NO_HASH_CHECK=1 to build without the check.
set -euo pipefail
export LC_ALL=C

OUT_DIR="${1:?usage: unemu/build.sh <output directory>}"
HOSTCC="${HOSTCC:-cc}"
: "${WATCOM:?set WATCOM to the Open Watcom installation (see unemu/toolchain.nix)}"

# SHA-256 of the files this tree builds with the pinned toolchain.
EXPECTED="
boxvmini.drv 3010d261ac953f989d472b7243d9badf9d5fc5ebfbdd1d26baf98475bc36fad3
boxvmini.vxd 3cf59d32a9fa5fc0a191277acc10a493f1498c39b44b5bc9d503d3d87bb72f0e
qemumini.drv 8ac5c50d35d32782d0e43570f2755669520c1c832360a45b19483089c949fd39
qemumini.vxd 2085c51753ecd1c6a080408f4013e09ccdb1ec1d46a985871c3b57321b1e9b61
vesamini.drv 7b543d8118e4b86d7a48c7626f741c96ab97778710f09b52c5100569ff92f4d3
vesamini.vxd 76d7bef32d526c2e1ff47aea3be44d6fad457672a4c35b6bd3d477aab8b418b4
vmwsmini.drv b18cad01c76b2d4b9284306beb0713a4e3e0b06163bb96122e4c71702b01ca29
vmwsmini.vxd a36bbc55d099c30afb4971fcfef377168dd5e4282b2921e459b47111b11db6ec
"

if command -v sha256sum >/dev/null 2>&1; then
	SHA256=(sha256sum)
else
	SHA256=(shasum -a 256)
fi

TOP="$(pwd)"
[ -f "$TOP/makefile" ] && [ -f "$TOP/vxd_vesa.c" ] && [ -f "$TOP/fixlink/fixlink.c" ] || {
	echo "run from the top of the source tree (with the fixlink submodule)" >&2
	exit 1
}
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Build in a clean copy of the tree, without unemu/ and git metadata. In a
# git checkout only the tracked files (as they are in the working tree, with
# the fixlink submodule) are copied; from a source archive the whole tree is.
# Either way, build products left in the source tree are then deleted from
# the copy, never from the tree itself.
if git -C "$TOP" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
	(cd "$TOP" && git ls-files -z --recurse-submodules) |
		perl -0 -ne 'print unless m{^unemu/}' |
		tar -C "$TOP" --null -T - -cf - | tar -C "$WORK" -xf -
else
	tar -C "$TOP" --exclude=./unemu --exclude=./.git --exclude=./fixlink/.git -cf - . | tar -C "$WORK" -xf -
fi
(
	cd "$WORK"
	rm -f ./*.obj ./*.o ./*.err ./*.lib ./*.drv ./*.vxd ./*.map ./*.res ./*.sym ./*.img \
		./fixlink.bin ./fixlink.exe res/*.obj res/*.o res/*.bin vmware/*.obj vmware/*.o
)

# The makefile is written for Open Watcom on a Windows host. On other hosts
# the tools write .o objects by default and need forward slashes, so the copy
# names the .obj outputs explicitly (as upstream's later makefile does). The
# compiler flags are otherwise unchanged.
perl -pi -e '
	s/^(CFLAGS\s*=[^\r\n]*?)[ \t]*(\r?\n)$/$1 -fo=.obj$2/;
	s/^(CFLAGS32\s*=[^\r\n]*?)[ \t]*(\r?\n)$/$1 -fo=.obj$2/;
	s/\bwasm -q /wasm -q -fo=\$@ /;
	s/^(\twcc -q )(\$\(INCS\))/$1-fo=.obj $2/;
' "$WORK/makefile"

(
	cd "$WORK"
	wmake -h \
		"INCS=-I$WATCOM/h/win -Iddk -Ivmware -I$WATCOM/h" \
		"FIXLINK_EXE=./fixlink.bin" \
		"FIXLINK_CC=$HOSTCC -Dstricmp=strcasecmp fixlink/fixlink.c -o ./fixlink.bin"
)

# wrc stamps the build time into the version resource (VS_FIXEDFILEINFO
# dwFileDateLS, 48 bytes after the FEEF04BDh signature). Replace it with
# SOURCE_DATE_EPOCH so the .drv bytes do not depend on when they were built.
# The NE header has no checksum, so nothing else changes.
# The published files use 2026-12-04T00:00:00Z.
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1796342400}"
for name in boxvmini.drv qemumini.drv vesamini.drv vmwsmini.drv; do
	perl -0777 -pi -e '
		my $sig = pack("V", 0xFEEF04BD);
		my $at = index($_, $sig);
		die "no VS_FIXEDFILEINFO in $ARGV\n" if $at < 0 || index($_, $sig, $at + 1) >= 0;
		substr($_, $at + 44, 8) = pack("VV", 0, $ENV{SOURCE_DATE_EPOCH});
	' "$WORK/$name"
done

status=0
for name in boxvmini.drv boxvmini.vxd qemumini.drv qemumini.vxd \
	vesamini.drv vesamini.vxd vmwsmini.drv vmwsmini.vxd; do
	cp "$WORK/$name" "$OUT_DIR/$name"
	actual="$("${SHA256[@]}" "$OUT_DIR/$name" | awk '{print $1}')"
	expected="$(printf '%s\n' "$EXPECTED" | awk -v n="$name" '$1 == n {print $2}')"
	if [ "${UNEMU_NO_HASH_CHECK:-0}" != 1 ] && [ "$actual" != "$expected" ]; then
		echo "$name: SHA-256 $actual differs from the published $expected" >&2
		status=1
	else
		echo "built $OUT_DIR/$name ($actual)"
	fi
done
exit $status
