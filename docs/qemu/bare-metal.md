# Run code at kernel and hypervisor privilege

`bare-build` compiles C and preprocessed assembly into a bootable ELF with debug
symbols. Use a Linux preset to choose the ELF compiler and architecture. The build
needs a compiler, assembler and linker.

`bare-run` boots an existing ELF directly with `qemu-system-<arch>`. The ELF carries
the debug symbols used by GDB and LLDB. Both stages work without a guest kernel or
Linux sysroot.

Give the payload a global `bare_main` function. In C, use `void bare_main(void)`.
In assembly, export `bare_main` and follow the target calling convention. Use
`BARE_ENTRY=<name>` to call a different global function. A quoted list of paths in
`BARE_SOURCE` builds and links assembly and C together.

```sh
./build.sh bare-build aarch64-linux-clang BARE_SOURCE=payload.c \
  BARE_OUTPUT=bin/aarch64-linux-clang/bare-metal/demo.elf
python3 scripts/runtime.py bare-run bin/aarch64-linux-clang/bare-metal/demo.elf
```

Without `BARE_OUTPUT`, the build prints the ELF path under `bin/<preset>/bare-metal/`.
When building for hypervisor privilege, select the same mode when booting the image.
The RV32 Linux compiler presets are available for `bare-build`. OpenSBI loads
the payload without a Linux sysroot.

```sh
./build.sh bare-build riscv64-linux-clang 'BARE_SOURCE=trap.S payload.c' \
  BARE_MODE=hypervisor BARE_OUTPUT=bin/riscv64-linux-clang/bare-metal/demo.elf &&
  python3 scripts/runtime.py bare-run bin/riscv64-linux-clang/bare-metal/demo.elf --mode hypervisor
```

The AArch64 example starts in EL1. The RISC-V example boots through OpenSBI into HS-mode.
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

| Architecture | `BARE_MODE=kernel` | `BARE_MODE=hypervisor` |
|---|---|---|
| x86_64 | 64-bit Ring 0 with identity-mapped low memory on the `q35` machine | Starts in Ring 0 with AMD SVM under TCG. With `--accel kvm`, QEMU requires the Linux host's nested VMX or SVM feature. The payload enters VMX operation or starts an SVM guest. |
| AArch64 | EL1 on the `virt` machine | TCG starts the payload in EL2. The payload configures the EL1 context and the EL2 exception vectors for transitions. |
| RV32 and RV64 | OpenSBI starts the payload in S-mode. TCG disables H. | TCG enables H and OpenSBI starts the payload in HS-mode. The payload configures its VS context and the HS trap vector. |

TCG translates guest CPU instructions on demand. KVM uses hardware virtualization
on a matching Linux host. The x86 Intel VMX path uses nested KVM. The TCG x86 path
uses AMD SVM. [QEMU TCG internals](https://www.qemu.org/docs/master/devel/tcg.html)

The startup code sets up the stack and masks interrupts. Add exception vectors,
interrupt handlers, device drivers and page tables as needed for your payload.
On RISC-V, integer-only `ilp32` or `lp64` is the default ABI and the toolchain
uses `medany` at the OpenSBI load address. Set `MARCH` for payloads that use an additional ISA extension, and select a QEMU CPU
that supports it with `--cpu`. The x86_64 C compiler disables the
red zone and the x86_64 and AArch64 C compilers use general-purpose registers by
default. Standard-library functions and compiler runtime calls must be supplied
by the payload if it uses them.

Use `CC`, `TRIPLE`, `AS`, `BINUTILS`, `LD`, `CFLAGS`, `ASMFLAGS` and `LDFLAGS` for
toolchain overrides. Use `--accel`, `--cpu`, `--memory`, or `--graphics` when booting the image. The startup code and linker layout select the board and
boot image. Use [full-system QEMU](system-mode.md) for a separately built image or
a different board.

## Inspect a transition with GDB or LLDB

Build the ELF, then start the VM paused at reset. The run prints the ELF and
socket paths.

```sh
socket_dir=$(mktemp -d)
./build.sh bare-build aarch64-linux-clang BARE_SOURCE=payload.S \
  BARE_MODE=hypervisor BARE_OUTPUT=bin/aarch64-linux-clang/bare-metal/el2.elf
python3 scripts/runtime.py bare-run bin/aarch64-linux-clang/bare-metal/el2.elf \
  --mode hypervisor --socket "$socket_dir/guest.sock"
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
