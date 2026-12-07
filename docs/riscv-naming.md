# RISC-V Naming

## RISC-V Naming & Orthogonal Classification

In RISC-V terminology, terms such as `RV64`, `RV64GC`, `lp64d`, `Sv39`, and `RVA22` belong to **five orthogonal axes**:

| axis | examples | what it specifies |
|---|---|---|
| **1. Base ISA (`XLEN`)** | `RV32I`, `RV32E`, `RV64I`, `RV128I` | Integer register width (`32` or `64` bits) and register count (`I` = 32 registers `x0`–`x31`, `E` = 16 registers `x0`–`x15` for tiny MCUs) |
| **2. ISA Extensions** | `M`, `A`, `F`, `D`, `G` (`IMAFDZicsr_Zifencei`), `C`, `B` (`Zba`+`Zbb`+`Zbs`), `V` (RVV 1.0), `H`, `Zicsr`, `Zifencei`, `Zicntr`, `Zicbom`, `Zfa`, `Zfh`, `Zk*`, `Zcmp` | Hardware instruction modules added on top of the base integer ISA |
| **3. psABI (`-mabi=`)** | `ilp32`, `ilp32f`, `ilp32d`, `ilp32e`, `lp64`, `lp64f`, `lp64d` | Data type sizes and whether floating-point arguments travel in integer registers (`a0`–`a7`) or FP registers (`fa0`–`fa7`) |
| **4. Virtual Memory (`Sv*`)** | `Sbare`, **`Sv32`** (RV32, 2-level), **`Sv39`** (RV64, 3-level, 512 GiB VA), **`Sv48`** (RV64, 4-level, 256 TiB VA), **`Sv57`** (RV64, 5-level, 128 PiB VA) | Supervisor-mode MMU page table format controlled by the `satp` CSR. User-space instructions (`add`, `ld`, `vadd`) are identical under `Sv39`, `Sv48`, and `Sv57`; only OS kernel page-table code cares about `Sv*` |
| **5. Platform Profiles** | `RVI20`, `RVA20U64`, **`RVA22U64`**, **`RVA23U64`**, `RVM23U32` | Yearly standard bundles of mandatory extensions adopted by distributions, firmware, and silicon vendors |

| ecosystem tier | canonical `-march` / profile | `-mabi` | typical targets |
|---|---|---|---|
| Ultra-low-cost 32-bit MCU | `rv32ec`, `rv32imc` | `ilp32e`, `ilp32` | WCH CH32V003 (`rv32ec`), Espressif ESP32-C2/C3 (`rv32imc`), bare-metal |
| Standard 32-bit MCU / RTOS (`RVM23`) | `rv32imac`, `rv32imafc_zba_zbb_zbs` | `ilp32`, `ilp32f` | Espressif ESP32-C6/P4, SiFive E-series, Zephyr, FreeRTOS, RV32 Linux (`Sv32`) |
| 64-bit Firmware & OS Kernel | `rv64imac` | `lp64` | OpenSBI, U-Boot, EDK2, Linux/BSD kernel mode (FPU disabled to avoid FP context-switch cost) |
| Baseline 64-bit Unix User-Space (`RVA20`) | `rv64gc` (`rv64imafdc_zicsr_zifencei`) | `lp64d` | Default user-space baseline for Linux, FreeBSD, OpenBSD, and NetBSD (`Sv39`/`Sv48` MMU) |
| Modern 64-bit Application Processor (`RVA22`) | `rva22u64` (`rv64gc` + `Zba_Zbb_Zbs` + `Zfhmin` + `Zicbom/z`) | `lp64d` | T-Head TH1520, Sophgo SG2042, modern Linux distribution baseline |
| Vector / Server / AI Processor (`RVA23`) | `rva23u64` (`rva22u64` + `V` [RVV 1.0] + `Zvbb` + `Zfa` + `Zacas` + `Zicfilp/ss`) | `lp64d` | SpacemiT K1/M1, SiFive P670/P870, QEMU (`-cpu rv64,v=true,zba=true,zbb=true,zbs=true`) |
