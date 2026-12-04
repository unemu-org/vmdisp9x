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
- `control: include stdint.h` — `control.c` uses `uint32_t` without
  including `<stdint.h>`; Open Watcom on a non-Windows host does not pull it
  in through another header. Upstream added the same line later (commit
  `105149a`). It does not change the built files.

The first three fixes are in `vxd_vesa.c`, `vxd_main.c`, `vxd_vdd_list.h`,
`vxd_lib.c` and `vxd_lib.h` and are meant for upstream submission.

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

## Licences

VMDisp9x and vmhal9x are under the MIT licence. The package's `license.txt`
names only JHRobotics, but the source files carry the MIT notices of
further holders, among them Jaroslav Hensl, Michal Necasek and Micah Dowty;
each file's own notice applies. The four `.drv` files link the Open Watcom
C runtime, which is under the Sybase Open Watcom Public License 1.0; the
complete source of every file in the package is the release asset
`vmdisp9x-<version>-src.tar` (see `unemu/BUILD.md`). Some vmhal9x headers
are derived from the Microsoft DDK (`d3dhal_ddk.h` carries a Microsoft
copyright notice) and its capability tables from D3DMINI; that is
upstream's code, unchanged here.
