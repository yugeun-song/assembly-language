# QEMU user mode and external debuggers

On Linux, `scripts/runtime.py run` and `test` select QEMU user mode for a Linux target with a different CPU.
Use `--qemu-user` to emulate the matching CPU too. The host needs `qemu-*` for the selected
architecture and the target runtime. `--debugger lldb` selects LLDB in the interactive debugger.
[QEMU user mode](https://www.qemu.org/docs/master/user/main.html).

## Connect a debugger

For a debugger in a separate terminal, start the stub and copy the socket path it prints.

```sh
socket_dir=$(mktemp -d)
./build.sh debug aarch64-linux-clang TARGET=aarch64/abi/standalone_main
python3 scripts/runtime.py debug bin/aarch64-linux-clang/debug/aarch64/abi/standalone_main \
  --socket "$socket_dir/main.sock"
```

Open `bin/aarch64-linux-clang/debug/aarch64/abi/standalone_main` with the chosen client.
For LLDB, set `platform.plugin.qemu-user.architecture` to the guest architecture, then run
`platform select qemu-user` before `target create <executable>`.
That platform keeps symbols for the emulated program when LLDB attaches to QEMU.
[LLVM issue 87463](https://github.com/llvm/llvm-project/issues/87463).

| Step | GDB | LLDB |
|---|---|---|
| Find guest runtime symbols | `set sysroot /path/to/guest/sysroot` | `target modules search-paths add / /path/to/guest/sysroot` |
| Attach | `target remote /path/to/main.sock` | `process connect -p gdb-remote unix-connect:///path/to/main.sock` |
| Stop at the function | `break main` then `continue` | `breakpoint set -n main` then `continue` |
| Locate and read the symbol | `info address main` and `disassemble /s main` | `image lookup -n main` and `disassemble -n main` |
| Inspect and step | `info registers`, `x/i $pc`, `stepi` | `register read`, `disassemble -p`, `thread step-inst` |

From a remote workstation, forward the host's Unix socket with
`ssh -N -L 127.0.0.1:1234:/path/to/main.sock qemu-host`. Then use
`target remote localhost:1234` in GDB or `gdb-remote localhost:1234` in LLDB.
[LLDB remote debugging](https://lldb.llvm.org/use/remote.html).

## Inspect the call arguments

Stop just before the output call in `main` to inspect how the arguments pass to the runtime.
The example adds 120 and 30 and prints 150. The local `.Larch` and `.Lfmt` labels name
strings. Read the string pointers with `x/s` in GDB or `memory read -f s` in LLDB.

| ABI | Format, architecture label, operands and result |
|---|---|
| System V AMD64 | `rdi`, `rsi`, `rdx`, `rcx`, `r8`. The variadic call clears `al`. |
| AArch64 ELF | `x0` through `x4` |
| RV32 and RV64 | `a0` through `a4`. The saved registers use `sw`/`lw` on RV32 and `sd`/`ld` on RV64. |
| Windows x64 UCRT | `r8` points to the format. The fifth argument on the stack points to four slots for the label, operands and result. |

See [full-system QEMU](system-mode.md) for guest kernels and firmware.
