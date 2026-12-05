# VMDisp9x for the unemu emulators

This repository is a fork of [VMDisp9x](https://github.com/JHRobotics/vmdisp9x)
(MIT), kept for the unemu emulators' Windows 9x machines on the Bochs VBE
(DISPI) display card. The branch is an upstream release plus the fixes listed
below; nothing else is changed.

Base: upstream tag `v1.2025.0.119` (`739eb72235cba62334f8b42448c9e9c87e7d2dd6`),
the source of the upstream release package `1.2025.0.119b`.

## Fixes on top of upstream

- `vesa: trap the Bochs DISPI ports for DOS windows` — the VESA build
  (`vesamini.vxd`) did not trap ports 1CEh/1CFh. A DOS window's video BIOS
  runs a mode set in the window's virtual machine, and a Bochs VBE BIOS
  (SeaVGABIOS, the Bochs/QEMU VGABIOS) writes DISPI ENABLE=0 on every
  standard VGA mode set. That write reached the real card and turned the
  desktop's high-resolution mode off while Windows kept drawing into it, so
  the desktop was garbled for as long as the window was open. The VESA build
  now reads the DISPI ID register at init; when it answers B0C0h-B0C5h it
  installs the same 1CEh/1CFh handlers the QEMU build uses (and the VMware
  build on QEMU): while Windows owns the screen, a DISPI access from any
  other virtual machine is dropped (writes are ignored, reads return no
  register value), and a full-screen virtual machine keeps physical access.
  The VESA build now also registers the miniVDD's ENABLE_TRAPS and
  DISPLAY_DRIVER_DISABLING callbacks, which the QEMU build already had: they
  switch the traps on when Windows takes the screen back and off when the
  display driver is disabled. They act only when the traps were installed.
  The handlers are used only if both install; if the second fails the first
  is removed and the driver behaves as before. Other cards are not probed
  beyond that one ID read and behave as before.
- `vesa: allow mode sets from DOS windows on Bochs DISPI` — the VESA build
  drops INT 10h AH=00h and AX=4F02h from DOS windows while the desktop is in
  a VESA mode (registry value `DosWindowSetMode`, default 0), because a
  real card's BIOS could reset the card from a window. A DOS game started
  in a window then kept running unseen. With the DISPI ports trapped the
  mode set cannot reach the card, so once both traps are installed the
  default is 1: the mode set runs in the window's virtual machine and
  Windows' display VDD switches the window to full screen for a graphics
  mode. A `DosWindowSetMode` registry value still wins either way. Other
  cards, and a Bochs DISPI card whose traps could not be installed, keep
  the default 0.
- `vxd_lib: report Install_IO_Handler failure` — the wrapper ignored the
  carry flag the VMM returns on failure; it now returns whether the handler
  was installed, and a `Remove_IO_Handler` wrapper is added. The QEMU and
  VMware builds ignore the result as before, so their behaviour does not
  change, but their `.vxd` bytes do.
- `drv: link no C runtime` — the four `.drv` files linked the Open Watcom
  C runtime (`clibs.lib`) for `_fmemcpy` and `_fmemset` only. They now link
  with `option nodefaultlibs` and call the driver's own `drv_fmemcpy` and
  `drv_fmemset` (`drvlib.c`), which keep the runtime functions' contract:
  far pointers, a 16-bit byte count, offsets that wrap within the segment,
  no overlap for the copy, and `dst` returned. The link maps list only this
  tree's object files, plus `windows.lib` and `dibeng.lib` as import
  libraries (they add import records, no code). The `.vxd` files already
  linked with `option nodefaultlibs`.
- `init: lock the code segment through "_CODE"` — `DriverInit` found its
  code segment through a pointer based on `__segname("_TEXT")`. Built with
  Open Watcom v2, that made the linker add an empty `_TEXT` segment of class
  `FAR_DATA` and relocate the reference to it, a third segment the `.drv`
  does not contain (wdump: `invalid segment`). Windows 95 then refused to
  load the driver and fell back to VGA ("There is a problem with your
  display settings"); upstream's release was built with another Open Watcom
  and is not affected. `__segname("_CODE")` names the module's code
  segment, which the linker combines into the driver's one code segment,
  and the relocation is an ordinary movable entry again. Without this fix
  the earlier unemu builds' `.drv` files did not load; those releases
  shipped only `vesamini.vxd`.
- `control: include stdint.h` — `control.c` uses `uint32_t` without
  including `<stdint.h>`; Open Watcom on a non-Windows host does not pull it
  in through another header. Upstream added the same line later (commit
  `105149a`). It does not change the built files.

The first three fixes are in `vxd_vesa.c`, `vxd_main.c`, `vxd_vdd_list.h`,
`vxd_lib.c` and `vxd_lib.h`; the runtime and code-segment fixes in the
makefile, `drvlib.c`, `drvlib.h`, `dddrv.c`, `dibcall.c`, `enable.c`,
`control.c` and `init.c`. All of them are meant for upstream submission.

The DISPI ID probe at init saves the word at port 1CEh, writes index 0 to
1CEh, reads 1CFh and writes the saved word back. It is the same probe the
`boxvmini` and `qemumini` builds make. On a real card that decodes
1CEh/1CFh for something else (ATI's extended register ports, for example)
the index write reaches that card's registers once at boot; the VESA
build did not touch these ports before.

## Building

`unemu/build.sh` rebuilds the eight display driver files of the release
package (`boxvmini`, `qemumini`, `vesamini`, `vmwsmini`, each `.drv` and
`.vxd`) from this tree and checks their SHA-256 values. See `unemu/BUILD.md`
for the toolchain and the published hashes.

## Installing on Windows 95

These steps were run in unemupc on Windows 95 OSR2 with the standard VGA
driver, on the Bochs VBE card, with the package's files in the folder
`C:\VMDISP9X`:

1. Unpack the package into a folder (the `-dos` zip has 8.3 names for FAT
   disks).
2. Open Display Properties: Control Panel, Display, or Start, Run,
   `control desk.cpl`.
3. On the Settings tab, click Advanced Properties. On its Adapter tab,
   click Change...
4. In Select Device, click Have Disk..., type the folder (`C:\VMDISP9X`) in
   "Copy manufacturer's files from" and click OK.
5. Select Device lists "VESA ISA Adapter" as compatible; click OK. Windows
   copies the files, and the Adapter tab shows VESA ISA Adapter by
   JHRobotics with the files `vesamini.drv`, `*vdd` and `vesamini.vxd`.
6. Click Close, then Close in Display Properties, and Yes to restart.

After the restart the desktop came up at 640x480 in 16-bit colour through
the Bochs DISPI interface. From a floppy disk the path would be `A:\`;
that was not run, because Windows 95's protected-mode floppy driver does
not read the emulator's floppy drive yet ("The device is not ready").

## What the release packages hold

Each release has two packages. `…-driver-2d.zip` is upstream's package
with the fork's driver files, including upstream's vmhal9x files, which
provide the DirectDraw and Direct3D HAL. `…-driver-2d-nohal.zip` (since
`v1.2025.0.119-unemu5`) holds only the eight driver files, the
documentation and an INF that installs no vmhal9x file. Without the HAL,
DirectDraw programs run on DirectX's software emulation. The vmhal9x
files hold code that is not under the MIT licence (see "Licences");
the package without HAL is MIT throughout (its notices are in its
`unemu.txt`, `unemu/package-note-nohal.txt`).

The full package is upstream's `1.2025.0.119b` 2D package with the
eight driver files replaced by builds of this tree: `boxvmini.drv`,
`boxvmini.vxd`, `qemumini.drv`, `qemumini.vxd`, `vesamini.drv`,
`vesamini.vxd`, `vmwsmini.drv` and `vmwsmini.vxd` (hashes in
`unemu/BUILD.md`). These files are upstream's bytes, unchanged:
`vmhal9x.dll`, `vmhal486.dll`, `vmdisp9x.dll`, `tray3d.exe`,
`vesamode.exe`, `vmdisp9x.inf`, `readme.txt`, `license.txt` and
`version.txt`. `unemu.txt` (`unemu/package-note.txt`) is added. No file
of the package links a C runtime library: the driver files as described
above, and the vmhal9x files use vmhal9x's own `nocrt` (MIT No Attribution) in place of
one. vmhal9x's makefile does pass `-lgcc` to the MinGW linker, see
"Licences".

## Licences

`unemu.txt` in the package (`unemu/package-note.txt`) lists every
copyright holder whose code is compiled into a package file, with the
source files and package files concerned, followed by the MIT, MIT No
Attribution and Unlicense texts. For the eight driver files the list comes
from the dependency records the compiler writes into each linked object;
for the vmhal9x files from vmhal9x's makefile object lists and the
`#include` files of those sources, read statically.

Everything in the package is under the MIT licence, except as noted here
and in `unemu.txt`: vmhal9x's `nocrt` submodule is MIT No Attribution,
`nocrt_math.c` in it is public domain (from the mingw-w64 runtime), and
the `regex` submodule (regex-nocrt, in `vmdisp9x.dll`) is under the
Unlicense. The VMware SVGA headers and `svga.c` (VMware, Inc.) and
`vmware/pci.c` (Micah Dowty) in the `.vxd` files are MIT.
VMDisp9x and vmhal9x are MIT. The package's `license.txt` names only
JHRobotics, but the source files carry the MIT notices of further holders,
among them Jaroslav Hensl, Michal Necasek, Philip Kelley and Micah Dowty;
each file's own notice applies. `vmware/pci.c` (Copyright (c) 2008-2009
Micah Dowty, MIT) is linked into all four `.vxd` files. `vesamode.exe`
links `vesa/regdelnode.c`, Microsoft's documentation sample "Deleting a Key
with Subkeys" (MicrosoftDocs/win32, MIT, Copyright (c) Microsoft
Corporation).

The release asset `vmdisp9x-<version>-src.tar` holds the source of every
file in the package (see `unemu/BUILD.md`), less two files that cannot be
redistributed in an open set: vmhal9x's `d3dhal_ddk.h` (below) and
`regex/scripts/exrex.py`, regex-nocrt's test script under
AGPL-3.0-or-later, which no build uses. The tar's `SOURCES.txt` names
both. `v1.2025.0.119-unemu4` is the first release without them; earlier
source tars still hold both files.

Some notices are not plain licence grants. The `.drv` version resources
and `vmdisp9x.inf` name The OS/2 Museum. `vmm.h`, in every `.vxd`, says
it is made partly from the Windows 98 DDK headers and from a tutorial
sample by Bryan A. Woodruff. `drv_is_p2()` in `drvlib.c`, in every
`.drv`, is upstream's CPUID check and names a prowaretech.com article
whose terms are not known.

Some vmhal9x sources say that parts come from Wine or its Wine9x port
(LGPL-2.1-or-later): `mesa3d_draw6.c` takes a comment and the spot-light
formula from wined3d's `stateblock.c`, `mesa3d.c` copies Wine comments
and blend handling, and `mesa3d_chroma.c` says it is "ported from
Wine9x/surface.c"; all three are in `vmhal9x.dll`. `mesa3d_matrix.c`
says it is "mostly borrowed from libglu" (SGI Free Software License
B 2.0) without that notice. `d3d.c`, `x86.h` and `mesa3d*.c` quote DDK
text in comments. The package without HAL contains none of this.

Some vmhal9x sources are derived from the Microsoft DDK and are upstream's
code, unchanged here: `d3dhal_ddk.h` carries a Microsoft copyright notice
with no licence grant (Microsoft's `d3dhal.h` from the Windows 98 DDK;
the vmhal9x build needs it, but the source tar leaves it out),
`ddrawi_ddk.h` keeps DDK comment text, and its capability tables come from
D3DMINI. The six `DEFINE_GUID` interface identifiers of `ddrawi_ddk.h`
(`GUID_VideoPortCallbacks`, `GUID_ColorControlCallbacks`,
`GUID_VideoPortCaps`, `GUID_KernelCallbacks`, `GUID_KernelCaps`,
`GUID_MotionCompCallbacks`) end up as data in `vmhal9x.dll`, each once;
`vmhal486.dll` and `vmdisp9x.dll` hold none of them. `vmhal486.dll` is
vmhal9x built without its Direct3D part (no `D3DHAL`, so none of the
`d3d.c` and `mesa3d*.c` objects): it contains no OSMesa text, and the
Direct3D and Mesa names it does contain (`d3d8.dll`, `d3d9.dll`,
`Direct3DCreate8`/`9`, `mesa3d.dll`, `mesa89.dll`, `mesa99.dll`) are the
library names and entry points `wine.c` looks up, not linked code.

vmhal9x links `vmhal9x.dll`, `vmhal486.dll`, `vmdisp9x.dll`, `tray3d.exe`
and `vesamode.exe` with `-nostdlib -nodefaultlibs` and then `-lgcc`, GCC's
low-level support library (GPL with the GCC Runtime Library Exception,
which lets the linked program be distributed under its own terms). A check
of the five files found one libgcc routine, `___chkstk_ms`, in
`vmdisp9x.dll` and none in the other four.
