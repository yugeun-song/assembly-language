# Full-system QEMU and privilege levels

To compile and boot your own C or assembly without a guest OS, use
[`build.sh bare-build` and `scripts/run.py --bare`](bare-metal.md).

Use `qemu-system` with a kernel or boot disk and the guest architecture. TCG supports
different host and guest CPUs. KVM, HVF and WHPX require a matching host architecture and
a QEMU build with that accelerator. Use `--machine` for a guest that needs a specific
board. `--firmware` supplies a firmware image and `--disk` attaches a raw image in snapshot
mode. Use `--memory` and `--graphics` for guests that need more RAM or a display.
[QEMU system emulation](https://www.qemu.org/docs/master/system/introduction.html),
[Direct Linux boot](https://www.qemu.org/docs/master/system/linuxboot.html).

On Apple Silicon, start an AArch64 Linux guest with HVF. The Linux image needs a bootable
initramfs, or a root disk with the corresponding kernel command line.

```sh
python3 scripts/run.py --system aarch64 --accel hvf \
  --kernel "$LINUX_IMAGE" --initrd "$LINUX_INITRAMFS" --kernel-args console=ttyAMA0
```

Use `--accel tcg` for a different guest architecture. Add `--virtualization` for AArch64
EL2 or the RISC-V H extension. x86 TCG boots through the guest's kernel and user privilege
levels. Nested hardware virtualization depends on the host and its accelerator configuration.
[Arm virt machine](https://www.qemu.org/docs/master/system/arm/virt.html),
[RISC-V virt machine](https://www.qemu.org/docs/master/system/riscv/virt.html).

## Boot RISC-V with OpenSBI

The RV32 and RV64 system commands boot with QEMU's bundled OpenSBI by default. Set
`--firmware` to use another OpenSBI image for the same architecture. OpenSBI starts the
guest kernel in supervisor mode. QEMU user mode starts the Linux process directly.

With TCG, RV32 and RV64 use QEMU's `max` CPU model. Set `--cpu rv32` or
`--cpu rv64` to reproduce a guest's base CPU model.

## Debug a guest kernel

For a kernel debugging session, add `--socket <path>` or `--gdb-port <port>` and open the matching unstripped
`vmlinux`. For a Linux debug boot, include the console setting and `nokaslr` in `--kernel-args`
when the kernel supports it. The stub waits at reset. Attach and continue to a breakpoint
in the kernel. Instruction pairs to inspect include `syscall`/`sysret` on x86-64,
`svc`/`eret` on AArch64 and `ecall`/`sret` on RISC-V. Kernel entry labels vary by build.
`--ssh-port <port>` forwards a loopback port to the SSH service of an installed guest for remote
shell access and debugger tunnels.
[QEMU GDB usage](https://www.qemu.org/docs/master/system/gdb.html).

See the [socket commands for GDB and LLDB](user-mode.md#connect-a-debugger). Keep the debugger's default platform for system emulation.

## Debug an application in a guest

For applications inside a VM, run the target OS's debugger there, or use a guest debug server
and connect from the host. The host debugger needs an unstripped copy of the same executable.
The QEMU system stub exposes the VM's CPU for firmware, kernel and hypervisor debugging.
[QEMU GDB usage](https://www.qemu.org/docs/master/system/gdb.html).

## Build QEMU

When building QEMU on Linux, select the system and user-mode targets in its build directory.

```sh
../configure --target-list=x86_64-softmmu,aarch64-softmmu,riscv32-softmmu,riscv64-softmmu,x86_64-linux-user,aarch64-linux-user,riscv32-linux-user,riscv64-linux-user
ninja
```

On macOS or Windows, select the system targets. Run Linux user-mode emulators inside
Linux. QEMU 11 requires a 64-bit host, so RV32 is a QEMU guest target.
[QEMU build instructions](https://www.qemu.org/download/),
[QEMU removed features](https://www.qemu.org/docs/master/about/removed-features.html).
