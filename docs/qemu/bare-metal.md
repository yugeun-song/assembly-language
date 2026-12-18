# Run code at kernel and hypervisor privilege

`build.sh bare-build` compiles C and assembly (`.s`/`.S`) into a bootable bare-metal ELF with debug symbols and a standard `PT_NOTE` (`BARE`) marker. `scripts/run.py --bare` inspects the ELF header and `PT_NOTE` to verify that the image is a bare-metal ELF (rejecting user-mode ELFs) and boots it with `qemu-system-<arch>`. Add `--debug` to pause QEMU at reset and attach GDB or LLDB in the same terminal.

Give the payload a global `bare_main` function. In C, use `void bare_main(void)`.
In assembly, export `bare_main` and follow the target calling convention. Use
`BARE_ENTRY=<name>` to call a different global function, and a quoted list in
`BARE_SOURCE` to link multiple files.

```sh
# Modern --flag + positional source style:
./build.sh --bare-metal aarch64-linux-gcc payload.s --mode el3 --addr-mode 4k-52 -o bin/el3.elf
python3 scripts/run.py --bare bin/el3.elf
python3 scripts/run.py --bare --debug bin/el3.elf

# Equivalent KEY=VALUE style:
./build.sh bare-build aarch64-linux-gcc BARE_SOURCE=payload.s \
  BARE_ADDR_MODE=4k-52 BARE_OUTPUT=bin/aarch64-linux-gcc/bare-metal/demo.elf
```

Without `BARE_OUTPUT`, the build prints the ELF path under `bin/<preset>/bare-metal/`.
When building for hypervisor privilege, select the same mode when booting the image.
The RV32 Linux compiler presets are available for `bare-build`. OpenSBI loads
the payload without a Linux sysroot.

```sh
./build.sh bare-build riscv64-linux-clang 'BARE_SOURCE=trap.S payload.c' \
  BARE_MODE=hypervisor BARE_OUTPUT=bin/riscv64-linux-clang/bare-metal/demo.elf &&
  python3 scripts/run.py --bare bin/riscv64-linux-clang/bare-metal/demo.elf
```

The first AArch64 command starts in Secure EL3 (`--mode el3`); omitting `BARE_MODE`
(as in the `KEY=VALUE` example) defaults to EL1. The RISC-V example boots through
OpenSBI into HS-mode.
If the payload returns, the startup code parks the CPU. In the serial console,
press **Ctrl+A**, then **X** to exit QEMU.

## Sources and build outputs

| Path | Role |
|---|---|
| `<arch>/abi/` or `riscv/rv{32,64}/abi/` | OS-hosted examples registered in `CMakeLists.txt` |
| `common/bare-metal/` | Shared CPU startup and link layout for payloads supplied through `BARE_SOURCE` |
| `build/<preset>/bare-metal/` | Bare-metal objects |
| `bin/<preset>/bare-metal/` | Bootable ELF output |
| `build/<preset>/` and `bin/<preset>/<mode>/` | Hosted build intermediates and executables |

Use `debug`, `release`, and `check` for the hosted examples. A bare-metal payload
can come from any source path. If you add a payload to the repository later, put
it under `<arch>/bare-metal/<topic>/` or `riscv/rv{32,64}/bare-metal/<topic>/`.

## Entry privilege and security levels (`BARE_MODE`)

Select the CPU privilege or security level with `BARE_MODE=<level>` during `bare-build`. The chosen level is stored in the ELF `PT_NOTE` (`BARE`) so `scripts/run.py --bare` configures QEMU automatically without repeating `--mode`.

| Architecture | `BARE_MODE` values (aliases) | Entry state |
|---|---|---|
| **`x86_64`** | `ring0` (`kernel`, default), `hypervisor`, `ring3` (`user`) | 64-bit Ring 0 (`q35`), Ring 0 with SVM/VMX, or Ring 3 via `iretq` |
| **`aarch64`** | `el3` (`secure`), `el2` (`hypervisor`), `el1` (`kernel`, default), `el0` (`user`) | Secure EL3 (`virt,secure=on,virtualization=on`), Non-secure EL2 (`virtualization=on`), EL1, or EL0t via `eret` |
| **`riscv64` / `riscv32`** | `m` (`machine`), `hs` (`hypervisor`), `s` (`kernel`, default), `u` (`user`) | M-mode (`-bios none` at `0x80000000`, physical `bare`), HS-mode (OpenSBI + `h=on`), S-mode (OpenSBI + `h=off`), or U-mode via `sret` |

## Virtual address and paging modes (`BARE_ADDR_MODE`)

Use `BARE_ADDR_MODE=<mode>` with `bare-build` to configure the startup translation tables and paging mode before `BARE_ENTRY` runs. Every enabled mode identity-maps low RAM and board MMIO so the payload can run and access the UART immediately.

| Architecture | Supported `BARE_ADDR_MODE` values | Default |
|---|---|---|
| x86_64 | `4level` (48-bit VA), `5level` / `la57` (57-bit VA, `CR4.LA57`) | `4level` |
| AArch64 | `bare` (MMU off), `4k-39`, `4k-48`, `4k-52` (LPA2), `16k-36`, `16k-47`, `16k-48`, `16k-52` (LPA2), `64k-42`, `64k-48`, `64k-52` (LPA) | `4k-48` |
| RV32 | `bare`, `sv32` (32-bit VA, 2-level) | `sv32` |
| RV64 | `bare`, `sv39` (39-bit VA), `sv48` (48-bit VA), `sv57` (57-bit VA) | `sv39` |

## Board memory map and `common/bare-metal/boards.json`

QEMU's `q35` and `virt` machine models fix their physical RAM and MMIO bus addresses inside QEMU's board implementation (a Device Tree passed via `-dtb` describes hardware to the guest but cannot relocate QEMU's virtual devices). To keep all repository-side board parameters under central control, [common/bare-metal/boards.json](../../common/bare-metal/boards.json) is the single source of truth read by both `cmake/bare-metal.cmake` and `scripts/run.py`.

Verified against **QEMU 11.1.4** (`info mtree -f`, `-m 1G`):

```text
x86_64 (q35, PVH, COM1 I/O 0x03f8)
  [0x00000000, 0x000fffff]  Reserved  Legacy low 1 MiB (IVT, BDA, VGA, Option ROM, BIOS)
  [0x00100000, 0x3fe00000]  Safe RAM  [load_min, load_max] (default load: 0x00100000)
  [0x00000000, 0x3fffffff]  Identity  Startup initial 1 GiB identity map
  [0x80000000, 0xffffffff]  Reserved  32-bit PCI MMIO hole (splits RAM when -m > 2G)
  [0xfffc0000, 0xffffffff]  Reserved  Top-of-4GiB BIOS reset ROM

aarch64 (virt, PL011 MMIO 0x09000000)
  [0x00000000, 0x3fffffff]  Reserved  Board MMIO (flash0/1, GIC 0x08000000, PL011, PCIe)
  [0x40000000, 0x4007ffff]  Reserved  Initial 512 KiB DTB / boot headroom
  [0x40080000, 0x7fe00000]  Safe RAM  [load_min, load_max] (default load: 0x40080000)
  [0x40000000, 0x7fffffff]  Identity  Startup MMU Normal RAM window (Device: [0x0, 0x3fffffff])

riscv64 (virt + OpenSBI, NS16550A MMIO 0x10000000)
  [0x00000000, 0x7fffffff]  Reserved  Board MMIO (MROM, ACLINT 0x02000000, PLIC 0x0c000000, UART, flash)
  [0x80000000, 0x801fffff]  Reserved  OpenSBI M-mode firmware (2 MiB)
  [0x80200000, 0xbfd00000]  Safe RAM  [load_min, load_max] (default load: 0x80200000)
  [0xbfe00000, 0xbfffffff]  Reserved  DTB at top of 1 GiB RAM
  [0x00000000, 0xffffffff]  Identity  Startup MMU 4 GiB identity map

riscv32 (virt + OpenSBI, NS16550A MMIO 0x10000000)
  [0x00000000, 0x7fffffff]  Reserved  Board MMIO (MROM, ACLINT, PLIC, UART, flash)
  [0x80000000, 0x803fffff]  Reserved  OpenSBI M-mode firmware (4 MiB)
  [0x80400000, 0xbfd00000]  Safe RAM  [load_min, load_max] (default load: 0x80400000)
  [0xbfe00000, 0xbfffffff]  Reserved  DTB at top of 1 GiB RAM
  [0x00000000, 0xffffffff]  Identity  Startup Sv32 4 GiB identity map
```

Use `BARE_LOAD_ADDRESS=0x...` to place the image at any `0x1000`-aligned address inside `[load_min, load_max]`. `cmake/bare-metal.cmake` rejects addresses that fall into reserved MMIO, firmware, or out-of-RAM regions.

### Effect of virtual DRAM size (`-m`) on the memory map

Verified on QEMU 11.1.4 with `-m 4G` (`-m 2G` on `riscv32`):

```text
x86_64 (q35, -m 4G)       RAM splits around the 2 GiB PCI MMIO hole:
  [0x0000000000, 0x000009ffff]  Low legacy RAM (640 KiB)
  [0x0000100000, 0x007fffffff]  Low extended RAM (2 GiB - 1 MiB)
  [0x0080000000, 0x00ffffffff]  PCI MMIO hole (no RAM)
  [0x0100000000, 0x017fffffff]  High RAM above 4 GiB (2 GiB)

aarch64 (virt, -m 4G)     Contiguous RAM below high PCIe ECAM:
  [0x0040000000, 0x013fffffff]  Contiguous RAM (4 GiB)
  [0x4010000000, 0x401fffffff]  High PCIe ECAM MMIO

riscv64 (virt, -m 4G)     Contiguous RAM below high PCIe MMIO:
  [0x0080000000, 0x017fffffff]  Contiguous RAM (4 GiB; OpenSBI bottom 2 MiB, DTB near top)
  [0x0400000000, 0x07ffffffff]  High PCIe MMIO window

riscv32 (virt, -m 2G)     Reaches top of 32-bit address space:
  [0x0080000000, 0x00ffffffff]  Contiguous RAM (2 GiB; OpenSBI bottom 4 MiB)
  [0x0300000000, 0x03ffffffff]  High PCIe MMIO window (34-bit PA)
```

TCG translates guest CPU instructions on demand. KVM uses hardware virtualization
on a matching Linux host. The x86 Intel VMX path uses nested KVM. The TCG x86 path
uses AMD SVM. [QEMU TCG internals](https://www.qemu.org/docs/master/devel/tcg.html)

The startup code sets up the stack, masks interrupts, and enables floating-point, SIMD, and vector units (`x87`/SSE/AVX on `x86_64`, FP/NEON/SVE on `aarch64`, and `F`/`D`/`V` via `sstatus.FS`/`VS` on RISC-V). Add exception vectors,
interrupt handlers, device drivers and page tables as needed for your payload.
Calling conventions and paging modes follow the Linux 7.4 kernel ELF baseline (`System V AMD64`, `AAPCS64`, `RISC-V psABI`, and the full paging matrix above), with two intentional study-oriented differences: FP/SIMD/vector units and ABIs (`lp64d`/`ilp32d`, SSE/AVX, NEON/SVE) stay enabled by default, and `x86_64` omits `-mno-red-zone` (and `-mcmodel=kernel`, since payloads link at low physical addresses rather than the upper 2 GiB). Set `MARCH` for payloads that use an additional ISA extension, and select a QEMU CPU
that supports it with `--cpu`. If you enable interrupts in C payloads on `x86_64`, pass `CFLAGS=-mno-red-zone`. Standard-library functions and compiler runtime calls must be supplied
by the payload if it uses them.

Use `CC`, `TRIPLE`, `AS`, `BINUTILS`, `LD`, `CFLAGS`, `ASMFLAGS` and `LDFLAGS` for
toolchain overrides. Use `--accel`, `--cpu`, `--memory`, or `--graphics` when booting the image. The startup code and linker layout select the board and
boot image. Use [full-system QEMU](system-mode.md) for a separately built image or
a different board.

## Inspect a transition with GDB or LLDB

For single-terminal debugging, pass `--bare --debug` to `scripts/run.py`:

```sh
python3 scripts/run.py --bare --debug bin/aarch64-linux-clang/bare-metal/el2.elf
```

To attach an external debugger from a second terminal instead, pass `--socket`:

```sh
socket_dir=$(mktemp -d)
python3 scripts/run.py --bare bin/aarch64-linux-clang/bare-metal/el2.elf \
  --socket "$socket_dir/guest.sock"
```

Open the printed ELF in GDB or LLDB in a second terminal. Keep the debugger's
default platform for system emulation.

| Task | GDB | LLDB |
|---|---|---|
| Connect | `target remote /path/to/guest.sock` | `process connect -p gdb-remote unix-connect:///path/to/guest.sock` |
| Stop at the payload | `break bare_main`, then `continue` | `breakpoint set -n bare_main`, then `continue` |
| Step an instruction | `stepi` | `thread step-inst` |
| Read CPU registers | `info registers` | `register read` |

Set breakpoints on both sides of a transition and compare the privilege and
exception state at each stop. AArch64 can show EL via `CurrentEL` and the cause
of a trap via `ESR_EL2`. RISC-V can show a VS environment call in `scause` and the
previous virtualization state in `hstatus`. On x86, look at the VM-exit reason
in the VMCS or VMCB. [QEMU GDB usage](https://www.qemu.org/docs/master/system/gdb.html)
