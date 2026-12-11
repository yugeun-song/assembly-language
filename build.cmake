cmake_minimum_required(VERSION 3.21)

# Stops the script with "error: <text>" for a user error, such as a wrong argument, a missing
# tool or a failed build: the text says what is wrong, so the call stack that
# message(FATAL_ERROR) prints would only hide it. CMake before 3.29 has no cmake_language(EXIT),
# so there the text goes through FATAL_ERROR. Internal errors of this script keep
# message(FATAL_ERROR "internal error: ..."), whose call stack shows where they happened.
function(fail text)
    if(CMAKE_VERSION VERSION_LESS 3.29)
        message(FATAL_ERROR "${text}")
    endif()
    message(NOTICE "error: ${text}")
    cmake_language(EXIT 1)
endfunction()

set(ROOT_DIR "${CMAKE_CURRENT_LIST_DIR}")
get_filename_component(ROOT_NAME "${ROOT_DIR}" NAME)

include("${ROOT_DIR}/cmake/host.cmake")
cmake_host_system_information(RESULT host_os QUERY OS_NAME)
cmake_host_system_information(RESULT raw_host_arch QUERY OS_PLATFORM)
normalize_arch(host_arch "${raw_host_arch}")
string(TOLOWER "${host_os}" host_os_lower)
if(host_os_lower STREQUAL "darwin")
    set(host_os_lower macos)
endif()

include("${ROOT_DIR}/cmake/presets.cmake")
include("${ROOT_DIR}/cmake/bare-metal.cmake")
include("${ROOT_DIR}/cmake/diagnose.cmake")
include("${ROOT_DIR}/cmake/doctor.cmake")
include("${ROOT_DIR}/cmake/container.cmake")

set(CONFIGS Debug Sanitize Release)
string(TOLOWER "${CONFIGS}" config_words)
set(COMMANDS all ${config_words} check bare-build clean distclean doctor)
set(BARE_ONLY_PRESETS riscv32-linux-gcc riscv32-linux-clang)
set(RUNTIME_COMMANDS run debugger qemu-system bare-run bare-debug)
set(TOOL_COMMANDS
    index compdb clean-index unused format format-check check-column-limit
    list check-asm check-agents info disasm audit tidy clangd-check
)
set(VARIABLES
    PROFILE
    SANITIZE
    CC
    TRIPLE
    SYSROOT
    LIBC
    AS
    BINUTILS
    LD
    MARCH
    CFLAGS
    ASMFLAGS
    LDFLAGS
    LTO
    CRT
    VCTOOLS
    VCTOOLS_VERSION
    WINSDK
    WINSDK_VERSION
    TARGET
    BARE_SOURCE
    BARE_MODE
    BARE_ADDR_MODE
    BARE_LOAD_ADDRESS
    BARE_ENTRY
    BARE_OUTPUT
    JOBS
    WSL
    WSL_DIR
    CONTAINER
    CONTAINER_ARCH
)
# Variables that may be given without a value.
set(EMPTY_VARIABLES CFLAGS ASMFLAGS LDFLAGS WSL CONTAINER)
set(WINDOWS_VARIABLES CRT VCTOOLS VCTOOLS_VERSION WINSDK WINSDK_VERSION)
set(CRT_dynamic "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")
set(CRT_static "MultiThreaded$<$<CONFIG:Debug>:Debug>")
set(NOT_PROGRAMS "\\.(pdb|ilk|lib|exp|dll|s|disasm|json)$")
set(ALL_debug debug sanitize)
set(ALL_sanitize sanitize)
set(ALL_release release)
if(NOT DEFINED BUILD_SCRIPT)
    set(BUILD_SCRIPT "cmake -P build.cmake --")
endif()
unset(preset CACHE)
unset(sanitize CACHE)
unset(profile CACHE)
unset(sysroot CACHE)
foreach(variable IN LISTS VARIABLES)
    unset(arg_${variable} CACHE)
endforeach()

set(help_hint "${BUILD_SCRIPT} -h")

set(usage [=[
usage: @BUILD_SCRIPT@ [command ...] [preset] [VARIABLE=value ...]

commands:
  all           build debug and sanitize, or build the selected PROFILE
  debug         build with full debug information
  sanitize      build with -fsanitize=SANITIZE
  release       build with optimization and supported hardening
  check         build Debug, Release, and Sanitize when the toolchain supports it
  bare-build    compile .c or .S into a bootable ELF
  clean         remove build products and bin/
  distclean     remove bin/ and build/
  doctor        check the compiler, SDK and build tools
  -h, --help    print help

Use scripts/run.py to run or debug built files, boot QEMU, or run tests.
Use scripts/tools.py for source and binary inspection.

variables (an unset variable keeps the value of the preset, else the default in parentheses,
else the choice of the toolchain):
  PROFILE=debug|sanitize|release
                         configuration to build with all (default: debug)
  SANITIZE=<list>        sanitizers for sanitize, comma-separated (address,undefined)
  CC=<name|path>         C compiler
  TRIPLE=<triple>        target triple of a clang preset
  SYSROOT=<dir>          target sysroot (or the SYSROOT environment variable); for windows,
                         the directory that holds VC/ and Windows Kits/
  LIBC=glibc|musl        select and verify a Linux libc with a matching compiler and sysroot
  AS=integrated|external
                         use the compiler's integrated assembler (Clang) or an external one
  BINUTILS=<dir>         search this directory for an external assembler named as
  LD=<name|path>         linker for -fuse-ld (absolute paths with Clang)
  MARCH=<isa>            architecture profile or extensions for C and assembly
  CFLAGS=<flags>         compile flags after those of the preset
  ASMFLAGS=<flags>      flags for the compiler driver when assembling .S sources
  LDFLAGS=<flags>        link flags after those of the preset
  LTO=on|off             link-time optimization in release (on)
  CRT=dynamic|static     C runtime of windows programs (dynamic)
  VCTOOLS=<dir>          windows: VC tools directory, such as VC/Tools/MSVC/<version>
  VCTOOLS_VERSION=<ver>  windows: VC tools version under SYSROOT
  WINSDK=<dir>           windows: Windows SDK directory, such as Windows Kits/10
  WINSDK_VERSION=<ver>   windows: Windows SDK version
  TARGET=<dir>/<name>    build one program; scripts/tools.py list prints the names
  BARE_SOURCE=<path>    bare-build: .c, .S, or .s file, or a quoted list of source paths
  BARE_ENTRY=<symbol>   bare-build: function to call after CPU and stack setup (bare_main)
  BARE_OUTPUT=<path>    bare-build: ELF path (default: a fresh directory in bin/<preset>/bare-metal/)
  BARE_MODE=<level>      bare-build: entry privilege / security level (default: kernel)
                         x86_64: ring0 (kernel), hypervisor, ring3 (user)
                         aarch64: el3 (secure), el2 (hypervisor), el1 (kernel), el0 (user)
                         riscv32/64: m (machine), hs (hypervisor), s (kernel), u (user)
  BARE_ADDR_MODE=<mode>  bare-build: paging / virtual address size mode per architecture
                         x86_64: 4level (default), 5level (la57)
                         aarch64: 4k-48 (default), bare, 4k-{39,52}, 16k-{36,47,48,52}, 64k-{42,48,52}
                         riscv32: sv32 (default), bare; riscv64: sv39 (default), bare, sv48, sv57
  BARE_LOAD_ADDRESS=<hex>
                         bare-build: override physical load address (0x1000-aligned RAM address)
  JOBS=<n>               number of parallel build jobs (Ninja's default)
  WSL[=<distro>]         on windows, copy the sources into WSL and run the commands there
                         (the default distribution)
  WSL_DIR=<dir>          absolute or ~/ path of that copy (~/.cache/@ROOT_NAME@)
  CONTAINER[=<image>]    on linux, copy the sources into a podman (or docker) container and run
                         the commands there; <image> is @CONTAINER_NAMES_TEXT@ (a Containerfile
                         in containers/) or an image reference such as
                         docker.io/library/ubuntu:24.04 (@DEFAULT_CONTAINER@)
  CONTAINER_ARCH=<arch>  architecture of that container, @CONTAINER_ARCHES_TEXT@; another one
                         than the host's runs through qemu-user binfmt (the host's)
  <preset>               configure preset to build (default: host architecture, OS and compiler)

@PRESETS_HELP@

Each mode builds into bin/<preset>/<mode>/ from build/<preset>/, where <preset> is named
<arch>-<os>-<cc>, for example bin/x86_64-linux-gcc/debug/.
With WSL or CONTAINER, these directories are in the copy, and the default preset is that of the
distribution.
Commands run in the order given. Commands, presets and variable names are case-insensitive;
values keep their case, except those of PROFILE, LTO and CRT.

Boot your own code without a guest OS:
  @BUILD_SCRIPT@ --bare-metal aarch64-linux-gcc payload.s --mode el3 --addr-mode 4k-52 -o bin/el3.elf
  @BUILD_SCRIPT@ bare-build aarch64-linux-clang BARE_SOURCE=payload.S
  python3 scripts/run.py --bare <printed ELF path>
  Bare-build also accepts riscv32-linux-gcc and riscv32-linux-clang.
  See docs/qemu/bare-metal.md for target modes and debugger commands.]=])
string(CONFIGURE "${usage}" usage @ONLY)
string(APPEND usage "\n\nTab completion: source scripts/shell-completion.sh in Bash or Zsh. "
    "In PowerShell, dot-source scripts/shell-completion.ps1.")
# On a windows host with WSL, the help names the page about the runs in WSL.
if(host_os STREQUAL "Windows" AND NOT DEFINED WSL_ORIGIN)
    find_program(help_wsl_tool wsl NO_CACHE)
    if(help_wsl_tool)
        string(APPEND usage
            "\n\nWSL is installed: '${BUILD_SCRIPT} -h WSL[=<distro>]' explains how the commands "
            "run in a WSL\ndistribution and lists the presets that the tools there build."
        )
    endif()
endif()
# On a linux host with a container engine, the help names the page about the runs in a container.
if(host_os STREQUAL "Linux" AND NOT DEFINED CONTAINER_ORIGIN)
    container_engine(help_engine)
    if(help_engine)
        get_filename_component(help_engine_name "${help_engine}" NAME)
        string(APPEND usage
            "\n\n${help_engine_name} is installed: '${BUILD_SCRIPT} -h CONTAINER[=<image>]' "
            "explains how the commands run in a\ncontainer and lists the presets that the tools "
            "there build."
        )
    endif()
endif()

# The <dir>/<name> of every add_program() line in CMakeLists.txt.
function(program_names out)
    file(STRINGS "${ROOT_DIR}/CMakeLists.txt" entries REGEX "^add_program\\(")
    set(names "")
    foreach(entry IN LISTS entries)
        if(entry MATCHES " NAME ([^ )]+)")
            list(APPEND names "${CMAKE_MATCH_1}")
        else()
            string(REGEX REPLACE "^add_program\\(([^ )]+)\\.[cS][ )].*$" "\\1" name "${entry}")
            list(APPEND names "${name}")
        endif()
    endforeach()
    set(${out} "${names}" PARENT_SCOPE)
endfunction()

# The help page of a run in WSL: the copy, and the presets as this distribution sees them.
if(DEFINED WSL_ORIGIN)
    set(wsl_distro "$ENV{WSL_DISTRO_NAME}")
    get_filename_component(origin_name "${WSL_ORIGIN}" NAME)
    string(REPLACE "/" "\\" windows_copy "${ROOT_DIR}")
    set(windows_copy "\\\\wsl.localhost\\${wsl_distro}${windows_copy}")
    set(wsl_usage [=[
WSL: the commands of @WSL_ORIGIN@ run in the distribution @wsl_distro@

Each run copies the files that git tracks or does not ignore into @ROOT_DIR@
through a pipe, never through /mnt/c, and runs the same command there, with the default preset
of this distribution. The copy keeps build/ and bin/, so builds stay incremental, and a file
deleted on Windows leaves the copy too. WSL_DIR=<dir> puts the copy elsewhere.

programs  @ROOT_DIR@/bin/<preset>/<mode>/
          @windows_copy@\bin\<preset>\<mode>\ from Windows
needs     cmake, ninja and the compiler of the preset in this distribution.
          Use scripts/run.py inside WSL to run the resulting Linux binaries.

examples
  @BUILD_SCRIPT@ debug
                build the default preset in this distribution
  @BUILD_SCRIPT@ debug aarch64-linux-gcc
                cross-build a Linux executable
  @BUILD_SCRIPT@ debug x86_64-windows-clang SYSROOT=<dir>
                a windows build, where <dir> holds VC and "Windows Kits", such as links to
                "/mnt/c/Program Files/Microsoft Visual Studio/<version>/<edition>/VC" and
                "/mnt/c/Program Files (x86)/Windows Kits"; only the headers and libraries
                come from /mnt/c

Visual Studio: pick the target system 'WSL: @wsl_distro@'. It keeps its own copy in
~/.vs/@origin_name@ and debugs through gdb's MI interpreter, so a gdb init file that fails
under MI (gdb --interpreter=mi shows it) stops every debug session.

@PRESETS_HELP@

A preset that is not supported here needs what its line names, in this distribution.]=])
    string(CONFIGURE "${wsl_usage}" wsl_usage @ONLY)
endif()
if(DEFINED CONTAINER_ORIGIN)
    container_usage(container_usage)
endif()

function(say text)
    execute_process(COMMAND "${CMAKE_COMMAND}" -E echo "=> ${text}")
endfunction()

function(echo_line text)
    execute_process(COMMAND "${CMAKE_COMMAND}" -E echo "${text}")
endfunction()

function(count_text out count singular plural)
    if(count EQUAL 1)
        set(${out} "1 ${singular}" PARENT_SCOPE)
    else()
        set(${out} "${count} ${plural}" PARENT_SCOPE)
    endif()
endfunction()

# The files of this checkout that a copy needs: tracked files and untracked ones that git does
# not ignore, or every file outside the build and tool directories when git is unavailable.
function(source_files out)
    execute_process(
        COMMAND git -c core.quotePath=false ls-files --cached --others --exclude-standard
        WORKING_DIRECTORY "${ROOT_DIR}"
        OUTPUT_VARIABLE listing
        RESULT_VARIABLE result
        ERROR_QUIET
    )
    if(result EQUAL 0 AND NOT listing STREQUAL "")
        string(REGEX REPLACE "\n$" "" listing "${listing}")
        string(REPLACE "\n" ";" files "${listing}")
    else()
        file(GLOB_RECURSE files LIST_DIRECTORIES false RELATIVE "${ROOT_DIR}" "${ROOT_DIR}/*")
        list(FILTER files EXCLUDE REGEX "^(\\.git|\\.vs|build|bin|out)/")
    endif()
    set(kept "")
    foreach(file IN LISTS files)
        # A tracked file that the working tree deleted is not copied.
        if(EXISTS "${ROOT_DIR}/${file}" AND NOT IS_DIRECTORY "${ROOT_DIR}/${file}")
            list(APPEND kept "${file}")
        endif()
    endforeach()
    set(${out} "${kept}" PARENT_SCOPE)
endfunction()

# Sets <out> to the files that git records as executable (mode 100755), such as build.sh. The
# archive of a Windows checkout loses that mode, because Windows files have none.
function(executable_files out)
    execute_process(
        COMMAND git -c core.quotePath=false ls-files --stage
        WORKING_DIRECTORY "${ROOT_DIR}"
        OUTPUT_VARIABLE listing
        RESULT_VARIABLE result
        ERROR_QUIET
    )
    set(files "")
    if(result EQUAL 0)
        string(REGEX MATCHALL "(^|\n)100755 [0-9a-f]+ [0-9]+\t[^\n]+" entries "${listing}")
        foreach(entry IN LISTS entries)
            string(REGEX REPLACE "^\n?100755 [0-9a-f]+ [0-9]+\t" "" file "${entry}")
            if(EXISTS "${ROOT_DIR}/${file}")
                list(APPEND files "${file}")
            endif()
        endforeach()
    endif()
    set(${out} "${files}" PARENT_SCOPE)
endfunction()

# Runs where the copy lives, in WSL or on this host for a container, with the tar archive of the
# sources on stdin. It resolves the directory argument ($1), refuses a nonempty directory that
# another checkout ($2) did not fill with the advice $4, unpacks the archive, deletes the files
# that the checkout no longer has, makes the files that follow $4 executable, and prints the
# directory. The stamp file $3 records the checkout. The build and bin directories of the copy
# stay, so the builds there are incremental.
set(SYNC_SCRIPT [=[
set -eu
export LC_ALL=C
case $1 in
    "~") dir=$HOME ;;
    "~/"*) dir=$HOME/${1#"~/"} ;;
    /*) dir=$1 ;;
    *) echo "internal error: '$1' is not an absolute path" >&2; exit 2 ;;
esac
stamp=$dir/$3
mkdir -p "$dir"
if [ -n "$(ls -A "$dir")" ] && [ "$(cat "$stamp" 2>/dev/null)" != "$2" ]; then
    echo "$dir holds files that did not come from $2; $4" >&2
    exit 3
fi
printf '%s\n' "$2" > "$stamp"
cd "$dir"
cat > "$3.tar"
tar -xf "$3.tar"
tar -tf "$3.tar" | sort > "$3.list"
find . -type f ! -path './build/*' ! -path './bin/*' ! -name "$3*" |
    sed 's|^\./||' | sort | comm -23 - "$3.list" |
    while IFS= read -r stale; do rm -f -- "$stale"; done
find . -mindepth 1 -type d -empty ! -path './build*' ! -path './bin*' -delete
rm -f "$3.tar" "$3.list"
shift 4
for file do
    if [ -f "$file" ]; then
        chmod +x -- "$file"
    fi
done
printf '%s' "$dir"
]=])

function(pack_sources stage out_count)
    source_files(files)
    list(LENGTH files file_count)
    file(MAKE_DIRECTORY "${stage}")
    list(JOIN files "\n" listing)
    file(WRITE "${stage}/files.txt" "${listing}\n")
    execute_process(
        COMMAND "${CMAKE_COMMAND}" -E tar cf "${stage}/sources.tar" --format=gnutar
            "--files-from=${stage}/files.txt"
        WORKING_DIRECTORY "${ROOT_DIR}"
        RESULT_VARIABLE result
    )
    file(REMOVE "${stage}/files.txt")
    if(NOT result EQUAL 0)
        fail("packing the sources into ${stage}/sources.tar failed")
    endif()
    set(${out_count} ${file_count} PARENT_SCOPE)
endfunction()

# Copies the sources into WSL over a pipe, so that nothing goes through the slow /mnt/c mount,
# and runs this script there with the same arguments, except WSL and WSL_DIR.
function(run_in_wsl)
    if(NOT host_os STREQUAL "Windows")
        fail("WSL works on a windows host; run ${BUILD_SCRIPT} in the distribution")
    endif()
    find_program(wsl_tool wsl NO_CACHE)
    if(NOT wsl_tool)
        fail("WSL: wsl.exe not found")
    endif()
    # wsl.exe prints its own messages, such as an unknown distribution, in UTF-16 unless this
    # variable asks for UTF-8, which the terminal can show.
    set(ENV{WSL_UTF8} 1)
    set(wsl "${wsl_tool}")
    set(wsl_word WSL)
    set(distro_text "the default WSL distribution")
    if(NOT arg_WSL STREQUAL "")
        list(APPEND wsl -d "${arg_WSL}")
        set(wsl_word "WSL=${arg_WSL}")
        set(distro_text "WSL distribution ${arg_WSL}")
    endif()
    set(remote_dir "~/.cache/${ROOT_NAME}")
    if(DEFINED arg_WSL_DIR)
        set(remote_dir "${arg_WSL_DIR}")
        string(APPEND wsl_word " WSL_DIR=${arg_WSL_DIR}")
    endif()
    if(NOT remote_dir MATCHES "^(~|~/.*|/.*)$")
        fail("WSL_DIR must be an absolute path or start with ~/, not '${remote_dir}'")
    endif()

    set(stage "${ROOT_DIR}/build/wsl")
    pack_sources("${stage}" file_count)
    executable_files(executables)
    execute_process(
        COMMAND ${wsl} -e sh -c "${SYNC_SCRIPT}" sh "${remote_dir}" "${ROOT_DIR}" .wsl-source
            "set WSL_DIR to another directory" ${executables}
        INPUT_FILE "${stage}/sources.tar"
        OUTPUT_VARIABLE remote_dir
        RESULT_VARIABLE result
    )
    file(REMOVE "${stage}/sources.tar")
    if(NOT result EQUAL 0)
        # wsl.exe prints why it cannot start the distribution on its standard output.
        string(STRIP "${remote_dir}" wsl_message)
        string(REGEX REPLACE "[\r\n]+" " " wsl_message "${wsl_message}")
        if(NOT wsl_message STREQUAL "")
            set(wsl_message ": ${wsl_message}")
        endif()
        fail("WSL: copying the sources into ${distro_text} failed${wsl_message}")
    endif()
    count_text(files_text ${file_count} file files)
    say("WSL: ${files_text} copied to ${remote_dir} in ${distro_text}")
    # The shell reports a distribution without cmake with its own exit status, 127.
    set(start_cmake [=[command -v cmake >/dev/null 2>&1 || exit 127; exec cmake "$@"]=])
    execute_process(
        COMMAND ${wsl} --cd "${remote_dir}" -e sh -c "${start_cmake}" sh
            "-DBUILD_SCRIPT=${BUILD_SCRIPT} ${wsl_word}" "-DWSL_ORIGIN=${ROOT_DIR}"
            -P build.cmake -- ${forward_args}
        RESULT_VARIABLE result
    )
    if(result EQUAL 127)
        string(CONCAT text
            "${distro_text} has no cmake on its PATH; install cmake, ninja and a C compiler "
            "there, such as with its package manager"
        )
        fail("${text}")
    elseif(result EQUAL 1 AND NOT CMAKE_VERSION VERSION_LESS 3.29)
        # This script in the distribution printed the error already.
        cmake_language(EXIT 1)
    elseif(NOT result EQUAL 0)
        fail("the commands in ${distro_text} failed")
    endif()
endfunction()

function(print_cli_completions prefix)
    string(TOUPPER "${prefix}" prefix_upper)
    if(prefix_upper MATCHES "^([A-Z_]+)=")
        set(key "${CMAKE_MATCH_1}")
        if(NOT key IN_LIST VARIABLES)
            return()
        endif()
        if(key STREQUAL "TARGET")
            program_names(values)
        elseif(key STREQUAL "PROFILE")
            set(values ${config_words})
        elseif(key STREQUAL "BARE_MODE")
            set(values
                kernel hypervisor secure machine user
                ring0 ring3 el3 el2 el1 el0 m hs s u
            )
        elseif(key STREQUAL "BARE_ADDR_MODE")
            set(values
                bare 4level 5level la57
                4k-39 4k-48 4k-52
                16k-36 16k-47 16k-48 16k-52
                64k-42 64k-48 64k-52
                sv32 sv39 sv48 sv57
            )
        elseif(key STREQUAL "BARE_LOAD_ADDRESS")
            set(values 0x00100000 0x40080000 0x80200000 0x80400000)
        elseif(key STREQUAL "AS")
            set(values integrated external)
        elseif(key STREQUAL "LIBC")
            set(values glibc musl)
        elseif(key STREQUAL "CRT")
            set(values dynamic static)
        elseif(key STREQUAL "LTO")
            set(values on off)
        else()
            return()
        endif()
        list(TRANSFORM values PREPEND "${key}=")
    elseif(prefix MATCHES "^--")
        set(values
            --help --bare-metal --bare --preset --target --profile
            --source --mode --addr-mode --load-address --entry --output
            --march --cc --ld --sysroot --jobs
        )
    else()
        set(values ${VARIABLES})
        list(TRANSFORM values APPEND "=")
        list(PREPEND values
            ${COMMANDS} ${PRESETS} ${BARE_ONLY_PRESETS}
            --bare-metal --bare -h --help
        )
    endif()
    set(matches "")
    foreach(value IN LISTS values)
        string(TOUPPER "${value}" value_upper)
        string(FIND "${value_upper}" "${prefix_upper}" start)
        if(start EQUAL 0)
            list(APPEND matches "${value}")
        endif()
    endforeach()
    if(matches)
        list(JOIN matches "\n" completions)
        echo_line("${completions}")
    endif()
endfunction()

set(first ${CMAKE_ARGC})
math(EXPR last "${CMAKE_ARGC} - 1")
foreach(i RANGE ${last})
    if(CMAKE_ARGV${i} STREQUAL "-P")
        math(EXPR first "${i} + 2")
        break()
    elseif(CMAKE_ARGV${i} MATCHES "^-P.")
        math(EXPR first "${i} + 1")
        break()
    endif()
endforeach()
if(first LESS CMAKE_ARGC AND CMAKE_ARGV${first} STREQUAL "--")
    math(EXPR first "${first} + 1")
endif()

if(first LESS CMAKE_ARGC AND CMAKE_ARGV${first} STREQUAL "--completion-list")
    math(EXPR prefix_index "${first} + 1")
    print_cli_completions("${CMAKE_ARGV${prefix_index}}")
    return()
endif()

set(commands "")
set(forward_args "")
set(help_requested FALSE)
set(bare_positional_sources "")
set(pending_flag "")
if(first LESS CMAKE_ARGC)
    foreach(i RANGE ${first} ${last})
        set(arg "${CMAKE_ARGV${i}}")
        string(TOLOWER "${arg}" word)
        set(key "")
        set(value "")
        if(NOT pending_flag STREQUAL "")
            set(key "${pending_flag}")
            set(value "${arg}")
            set(pending_flag "")
            if(key STREQUAL "PRESET")
                if(DEFINED preset)
                    fail("a second preset '${value}' after '${preset}'; name one preset")
                endif()
                if(NOT value IN_LIST PRESETS AND NOT value IN_LIST BARE_ONLY_PRESETS)
                    fail("no preset named '${value}'; '${help_hint}' lists the presets")
                endif()
                set(preset "${value}")
                list(APPEND forward_args "${value}")
                continue()
            elseif(key STREQUAL "BARE_SOURCE")
                list(APPEND bare_positional_sources "${value}")
                continue()
            elseif(DEFINED arg_${key})
                fail("${key} is given twice, as '${arg_${key}}' and as '${value}'")
            endif()
            set(arg_${key} "${value}")
            list(APPEND forward_args "${key}=${value}")
            continue()
        endif()
        if(word MATCHES "^(-h|--help|help)$")
            set(help_requested TRUE)
            list(APPEND forward_args "${arg}")
            continue()
        elseif(word STREQUAL "--bare-metal" OR word STREQUAL "--bare")
            if(NOT "bare-build" IN_LIST commands)
                list(APPEND commands bare-build)
                list(APPEND forward_args bare-build)
            endif()
            continue()
        elseif(arg MATCHES "^(--[a-z][a-z0-9-]*)=(.*)$")
            set(flag_name "${CMAKE_MATCH_1}")
            set(flag_val "${CMAKE_MATCH_2}")
            set(flag_map_key "")
            if(flag_name STREQUAL "--preset")
                set(flag_map_key PRESET)
            elseif(flag_name STREQUAL "--target")
                set(flag_map_key TARGET)
            elseif(flag_name STREQUAL "--profile")
                set(flag_map_key PROFILE)
            elseif(flag_name STREQUAL "--source")
                set(flag_map_key BARE_SOURCE)
            elseif(flag_name STREQUAL "--mode")
                set(flag_map_key BARE_MODE)
            elseif(flag_name STREQUAL "--addr-mode")
                set(flag_map_key BARE_ADDR_MODE)
            elseif(flag_name STREQUAL "--load-address")
                set(flag_map_key BARE_LOAD_ADDRESS)
            elseif(flag_name STREQUAL "--entry")
                set(flag_map_key BARE_ENTRY)
            elseif(flag_name STREQUAL "--output")
                set(flag_map_key BARE_OUTPUT)
            elseif(flag_name STREQUAL "--march")
                set(flag_map_key MARCH)
            elseif(flag_name STREQUAL "--cc")
                set(flag_map_key CC)
            elseif(flag_name STREQUAL "--ld")
                set(flag_map_key LD)
            elseif(flag_name STREQUAL "--sysroot")
                set(flag_map_key SYSROOT)
            elseif(flag_name STREQUAL "--jobs")
                set(flag_map_key JOBS)
            else()
                fail("unknown option '${flag_name}'; see '${help_hint}'")
            endif()
            if(flag_val STREQUAL "")
                fail("${flag_name} needs a value; see '${help_hint}'")
            endif()
            if(flag_map_key STREQUAL "PRESET")
                if(DEFINED preset)
                    fail("a second preset '${flag_val}' after '${preset}'; name one preset")
                endif()
                if(NOT flag_val IN_LIST PRESETS AND NOT flag_val IN_LIST BARE_ONLY_PRESETS)
                    fail("no preset named '${flag_val}'; '${help_hint}' lists the presets")
                endif()
                set(preset "${flag_val}")
                list(APPEND forward_args "${flag_val}")
            elseif(flag_map_key STREQUAL "BARE_SOURCE")
                list(APPEND bare_positional_sources "${flag_val}")
            elseif(DEFINED arg_${flag_map_key})
                fail("${flag_map_key} is given twice, as '${arg_${flag_map_key}}' and as '${flag_val}'")
            else()
                set(arg_${flag_map_key} "${flag_val}")
                list(APPEND forward_args "${flag_map_key}=${flag_val}")
            endif()
            continue()
        elseif(word MATCHES "^(-o|-j|--preset|--target|--profile|--source|--mode|--addr-mode|--load-address|--entry|--output|--march|--cc|--ld|--sysroot|--jobs)$")
            if(word STREQUAL "--preset")
                set(pending_flag PRESET)
            elseif(word STREQUAL "--target")
                set(pending_flag TARGET)
            elseif(word STREQUAL "--profile")
                set(pending_flag PROFILE)
            elseif(word STREQUAL "--source")
                set(pending_flag BARE_SOURCE)
            elseif(word STREQUAL "--mode")
                set(pending_flag BARE_MODE)
            elseif(word STREQUAL "--addr-mode")
                set(pending_flag BARE_ADDR_MODE)
            elseif(word STREQUAL "--load-address")
                set(pending_flag BARE_LOAD_ADDRESS)
            elseif(word STREQUAL "--entry")
                set(pending_flag BARE_ENTRY)
            elseif(word STREQUAL "--output" OR word STREQUAL "-o")
                set(pending_flag BARE_OUTPUT)
            elseif(word STREQUAL "--march")
                set(pending_flag MARCH)
            elseif(word STREQUAL "--cc")
                set(pending_flag CC)
            elseif(word STREQUAL "--ld")
                set(pending_flag LD)
            elseif(word STREQUAL "--sysroot")
                set(pending_flag SYSROOT)
            elseif(word STREQUAL "--jobs" OR word STREQUAL "-j")
                set(pending_flag JOBS)
            endif()
            continue()
        elseif(word STREQUAL "wsl")
            set(key WSL)
        elseif(word STREQUAL "container")
            set(key CONTAINER)
        elseif(arg MATCHES "^([A-Za-z_]+)=(.*)$")
            string(TOUPPER "${CMAKE_MATCH_1}" key)
            set(value "${CMAKE_MATCH_2}")
        elseif(arg MATCHES "\\.(c|S|s)$" AND (EXISTS "${ROOT_DIR}/${arg}" OR EXISTS "${arg}"))
            list(APPEND bare_positional_sources "${arg}")
            continue()
        endif()
        if(word IN_LIST COMMANDS)
            list(APPEND commands ${word})
        elseif(word IN_LIST RUNTIME_COMMANDS)
            fail("'${word}' moved to scripts/run.py; see its --help after building")
        elseif(word IN_LIST TOOL_COMMANDS)
            fail("'${word}' moved to scripts/tools.py; see its --help")
        elseif((word IN_LIST PRESETS OR word IN_LIST BARE_ONLY_PRESETS) AND NOT DEFINED preset)
            set(preset "${word}")
        elseif(key IN_LIST VARIABLES AND NOT DEFINED arg_${key})
            if(value STREQUAL "" AND NOT key IN_LIST EMPTY_VARIABLES)
                fail("${key} needs a value; see '${help_hint}'")
            endif()
            set(arg_${key} "${value}")
        elseif(word IN_LIST PRESETS OR word IN_LIST BARE_ONLY_PRESETS)
            fail("a second preset '${word}' after '${preset}'; name one preset")
        elseif(key IN_LIST VARIABLES)
            fail("${key} is given twice, as '${arg_${key}}' and as '${value}'")
        elseif(NOT key STREQUAL "")
            fail("unknown variable '${key}' in '${arg}'; see '${help_hint}'")
        elseif(word MATCHES "^[a-z0-9_]+-[a-z0-9_]+-[a-z0-9_]+$")
            fail("no preset named '${arg}'; '${help_hint}' lists the presets")
        else()
            fail("unknown argument '${arg}'; see '${help_hint}'")
        endif()
        if(NOT key MATCHES "^(WSL(_DIR)?|CONTAINER(_ARCH)?)$")
            list(APPEND forward_args "${arg}")
        endif()
    endforeach()
endif()
if(NOT pending_flag STREQUAL "")
    fail("missing value for ${pending_flag}; see '${help_hint}'")
endif()
if(bare_positional_sources)
    if(DEFINED arg_BARE_SOURCE)
        fail("BARE_SOURCE cannot be combined with positional/--source files")
    endif()
    list(JOIN bare_positional_sources " " bare_sources_joined)
    set(arg_BARE_SOURCE "${bare_sources_joined}")
    list(APPEND forward_args "BARE_SOURCE=${bare_sources_joined}")
endif()
if(DEFINED arg_WSL AND DEFINED arg_CONTAINER)
    fail("WSL and CONTAINER exclude each other; give one of them")
endif()
# Help with WSL or CONTAINER describes the copy there, so the copy prints it: a run in WSL
# defines WSL_ORIGIN, a run in a container CONTAINER_ORIGIN, and its help is the page about it.
if(help_requested AND DEFINED arg_WSL)
    run_in_wsl()
    return()
elseif(help_requested AND DEFINED arg_CONTAINER)
    run_in_container()
    return()
elseif(help_requested AND DEFINED WSL_ORIGIN)
    echo_line("${wsl_usage}")
    return()
elseif(help_requested AND DEFINED CONTAINER_ORIGIN)
    echo_line("${container_usage}")
    return()
elseif(help_requested)
    echo_line("${usage}")
    return()
endif()
if(commands STREQUAL "")
    set(commands all)
endif()

set(profile debug)
if(DEFINED arg_PROFILE)
    string(TOLOWER "${arg_PROFILE}" profile)
    if(NOT profile IN_LIST config_words)
        fail("PROFILE takes debug, sanitize or release, not '${arg_PROFILE}'")
    endif()
endif()
# A sanitize build that the command line asks for stops when the toolchain cannot link the
# sanitizers; all, which includes it on its own, skips it with a note instead.
set(sanitize_requested FALSE)
if("sanitize" IN_LIST commands OR profile STREQUAL "sanitize")
    set(sanitize_requested TRUE)
endif()
list(TRANSFORM commands REPLACE "^all$" "${ALL_${profile}}")
list(TRANSFORM commands REPLACE "^check$" "debug;sanitize;release")

set(sanitize address,undefined)
if(DEFINED arg_SANITIZE)
    if(NOT arg_SANITIZE MATCHES "^[a-z0-9_-]+(,[a-z0-9_-]+)*$")
        fail("SANITIZE takes a list such as address,undefined, not '${arg_SANITIZE}'")
    endif()
    set(sanitize "${arg_SANITIZE}")
endif()

set(lto ON)
if(DEFINED arg_LTO)
    string(TOUPPER "${arg_LTO}" lto)
    if(NOT lto MATCHES "^(ON|OFF)$")
        fail("LTO takes on or off, not '${arg_LTO}'")
    endif()
endif()

set(crt dynamic)
if(DEFINED arg_CRT)
    string(TOLOWER "${arg_CRT}" crt)
    if(NOT DEFINED CRT_${crt})
        fail("CRT takes dynamic or static, not '${arg_CRT}'")
    endif()
endif()

if(DEFINED arg_JOBS AND NOT arg_JOBS MATCHES "^[1-9][0-9]*$")
    fail("JOBS takes a positive number, not '${arg_JOBS}'")
endif()

if(DEFINED arg_TARGET)
    program_names(programs)
    if(NOT arg_TARGET IN_LIST programs)
        fail("no program named '${arg_TARGET}'; 'scripts/tools.py list' prints the <dir>/<name>s")
    endif()
    string(REPLACE "/" "_" target_name "${arg_TARGET}")
endif()
if(DEFINED arg_WSL_DIR AND NOT DEFINED arg_WSL)
    fail("WSL_DIR needs WSL; see '${help_hint}'")
endif()
if(DEFINED arg_CONTAINER_ARCH AND NOT DEFINED arg_CONTAINER)
    fail("CONTAINER_ARCH needs CONTAINER; see '${help_hint}'")
endif()
if(DEFINED arg_WSL)
    run_in_wsl()
    return()
endif()
if(DEFINED arg_CONTAINER)
    run_in_container()
    return()
endif()

if(DEFINED arg_SYSROOT)
    set(sysroot "${arg_SYSROOT}")
    set(ENV{SYSROOT} "${sysroot}")
endif()
if(NOT "$ENV{SYSROOT}" STREQUAL "" AND NOT IS_DIRECTORY "$ENV{SYSROOT}")
    fail("SYSROOT '$ENV{SYSROOT}' is not an existing directory")
endif()
if(DEFINED arg_CC)
    set(override_cc "${arg_CC}")
endif()
if(DEFINED arg_LD)
    set(override_ld "${arg_LD}")
endif()

set(preset_given TRUE)
if(NOT DEFINED preset)
    set(preset_given FALSE)
    set(requests_build ${commands})
    list(FILTER requests_build INCLUDE REGEX "^(debug|sanitize|release|bare-build|doctor)$")
    if(requests_build)
        select_default_preset(preset)
        if(preset_ERROR)
            fail("default target on ${host_arch}-${host_os_lower}: ${preset_ERROR}")
        endif()
        set(selected_compiler "${preset_COMPILER}")
        set(selected_preset "${preset}")
        if(DEFINED arg_CC OR DEFINED arg_TRIPLE)
            set(preset_given TRUE)
        endif()
        set(override_cc "${selected_compiler}")
        say("target: ${preset} (${selected_compiler})")
    else()
        set(candidates ${PRESETS})
        list(FILTER candidates INCLUDE REGEX "^${host_arch}-${host_os_lower}-")
        if(NOT candidates)
            set(candidates ${PRESETS})
        endif()
        list(GET candidates 0 preset)
    endif()
endif()
if(preset IN_LIST BARE_ONLY_PRESETS)
    if(NOT commands STREQUAL "bare-build")
        fail("${preset} is available for bare-build only")
    endif()
elseif(NOT preset IN_LIST PRESETS)
    fail("no preset '${preset}'; see '${help_hint}'")
endif()
string(REGEX MATCH "^([a-z0-9_]+)-([a-z0-9_]+)-([a-z0-9_]+)$" preset_parts "${preset}")
if(NOT preset_parts)
    message(FATAL_ERROR "internal error: preset '${preset}' does not match <arch>-<os>-<cc>")
endif()
set(preset_arch "${CMAKE_MATCH_1}")
set(preset_os "${CMAKE_MATCH_2}")
set(preset_cc "${CMAKE_MATCH_3}")
foreach(variable IN ITEMS BARE_SOURCE BARE_ENTRY BARE_OUTPUT BARE_MODE BARE_ADDR_MODE BARE_LOAD_ADDRESS)
    if(DEFINED arg_${variable} AND NOT "bare-build" IN_LIST commands)
        fail("${variable} needs bare-build")
    endif()
endforeach()
foreach(variable IN LISTS WINDOWS_VARIABLES)
    if(DEFINED arg_${variable} AND NOT preset_os STREQUAL "windows")
        fail("${variable} applies to windows presets, not to ${preset}")
    endif()
endforeach()
# clang takes the VC tools and the Windows SDK from a windows sysroot and ignores the options
# that name them one by one; it reads the VC tools version only with a sysroot.
if(preset_os STREQUAL "windows")
    if(NOT "$ENV{SYSROOT}" STREQUAL "" AND (DEFINED arg_VCTOOLS OR DEFINED arg_WINSDK))
        string(CONCAT text
            "SYSROOT names the VC tools and the Windows SDK, so it excludes VCTOOLS and WINSDK; "
            "pick versions under it with VCTOOLS_VERSION and WINSDK_VERSION"
        )
        fail("${text}")
    endif()
    if(DEFINED arg_VCTOOLS_VERSION AND "$ENV{SYSROOT}" STREQUAL "")
        string(CONCAT text
            "VCTOOLS_VERSION picks a version under SYSROOT; without SYSROOT, name the "
            "directory with VCTOOLS=<dir>"
        )
        fail("${text}")
    endif()
endif()
if(DEFINED arg_TRIPLE AND NOT preset_cc STREQUAL "clang")
    fail("TRIPLE applies to clang presets; ${preset} names its target by CC")
endif()
if(DEFINED sysroot OR DEFINED override_cc OR DEFINED override_ld)
    preset_problem(${preset} PRESET_PROBLEM_${preset})
    list(REMOVE_ITEM PRESETS_AVAILABLE ${preset})
    if(PRESET_PROBLEM_${preset} STREQUAL "")
        list(APPEND PRESETS_AVAILABLE ${preset})
    endif()
endif()

function(cache_entry out name)
    file(STRINGS "${binary_dir}/CMakeCache.txt" line REGEX "^${name}:[A-Z]+=")
    string(REGEX REPLACE "^${name}:[A-Z]+=" "" value "${line}")
    string(REPLACE "\\;" ";" value "${value}")
    set(${out} "${value}" PARENT_SCOPE)
endfunction()

# Reads the runner that the configure chose for the programs of this build, as
# cmake/runner.cmake describes it, into run_kind, run_command, run_sysroot and run_reason.
function(flag_path out path)
    file(TO_CMAKE_PATH "${path}" path)
    if(path MATCHES "[ \t]")
        set(path "\"${path}\"")
    endif()
    set(${out} "${path}" PARENT_SCOPE)
endfunction()

# The -D arguments of a configure: the variables of the command line over the values of the
# preset. Each argument goes to every configure, so a variable that a later command line omits
# returns to the value of the preset.
function(configure_definitions out)
    set(require_lto OFF)
    if(DEFINED arg_LTO AND lto)
        set(require_lto ON)
    endif()
    set(definitions "-DSANITIZE=${sanitize}" "-DENABLE_LTO=${lto}" "-DPROJECT_REQUIRE_LTO=${require_lto}")
    list(APPEND definitions
        "-DPROJECT_LIBC=${arg_LIBC}"
    )

    set(compiler "")
    set(is_native FALSE)
    if(preset_os STREQUAL host_os_lower AND preset_arch STREQUAL host_arch)
        set(is_native TRUE)
    endif()
    if(DEFINED arg_CC)
        set(compiler "${arg_CC}")
    elseif(DEFINED selected_compiler)
        set(compiler "${selected_compiler}")
    endif()
    list(APPEND definitions "-DPROJECT_CC=${compiler}")
    set(triple "${arg_TRIPLE}")
    if(triple STREQUAL "" AND arg_LIBC STREQUAL "musl" AND preset_cc STREQUAL "clang")
        set(triple "${preset_arch}-linux-musl")
    endif()
    if(DEFINED selected_compiler AND triple STREQUAL "" AND NOT preset_os STREQUAL "windows")
        list(APPEND definitions "-DCMAKE_C_COMPILER_TARGET=" "-DCMAKE_ASM_COMPILER_TARGET=")
    elseif(NOT triple STREQUAL "")
        list(APPEND definitions
            "-DCMAKE_C_COMPILER_TARGET=${triple}"
            "-DCMAKE_ASM_COMPILER_TARGET=${triple}"
        )
    endif()

    preset_value(${preset} c_flags cacheVariables CMAKE_C_FLAGS)
    preset_value(${preset} asm_flags cacheVariables CMAKE_ASM_FLAGS)
    preset_value(${preset} link_flags cacheVariables CMAKE_EXE_LINKER_FLAGS)
    if(DEFINED selected_compiler AND is_native AND preset_os STREQUAL "linux")
        string(REGEX REPLACE "(^| )-fuse-ld=[^ ]*" "" link_flags "${link_flags}")
    endif()
    set(target_sysroot "")
    if(DEFINED sysroot)
        set(target_sysroot "${sysroot}")
    elseif(NOT "$ENV{SYSROOT}" STREQUAL "")
        set(target_sysroot "$ENV{SYSROOT}")
    endif()
    if(NOT target_sysroot STREQUAL "" AND NOT IS_DIRECTORY "${target_sysroot}")
        fail("SYSROOT '${target_sysroot}' is not an existing directory")
    endif()
    if(DEFINED arg_LIBC)
        if(NOT preset_os STREQUAL "linux" OR NOT arg_LIBC MATCHES "^(glibc|musl)$")
            fail("LIBC takes glibc or musl for Linux presets; got '${arg_LIBC}' for ${preset}")
        endif()
        if(arg_LIBC STREQUAL "musl" AND preset_cc STREQUAL "clang" AND NOT is_native
           AND target_sysroot STREQUAL "")
            fail("cross Clang with LIBC=musl needs SYSROOT=<target musl sysroot>")
        endif()
    endif()
    if(preset_os STREQUAL "windows")
        # Without these options, clang finds the VC tools and the Windows SDK by itself.
        set(windows_options
            target_sysroot -Xmicrosoft-windows-sys-root
            arg_VCTOOLS -Xmicrosoft-visualc-tools-root
            arg_VCTOOLS_VERSION -Xmicrosoft-visualc-tools-version
            arg_WINSDK -Xmicrosoft-windows-sdk-root
            arg_WINSDK_VERSION -Xmicrosoft-windows-sdk-version
        )
        while(windows_options)
            list(POP_FRONT windows_options variable option)
            if(NOT "${${variable}}" STREQUAL "")
                flag_path(value "${${variable}}")
                string(APPEND c_flags " ${option} ${value}")
            endif()
        endwhile()
        list(APPEND definitions "-DCMAKE_MSVC_RUNTIME_LIBRARY=${CRT_${crt}}")
    elseif(NOT target_sysroot STREQUAL "" OR (is_native AND preset_os STREQUAL "linux"))
        list(APPEND definitions "-DCMAKE_SYSROOT=${target_sysroot}")
    endif()
    set(assembler "${arg_AS}")
    if(DEFINED arg_BINUTILS)
        if(assembler STREQUAL "integrated")
            fail("BINUTILS selects an external assembler; use AS=external")
        endif()
        get_filename_component(binutils "${arg_BINUTILS}" ABSOLUTE BASE_DIR "${ROOT_DIR}")
        find_program(binutils_as NAMES as PATHS "${binutils}" NO_DEFAULT_PATH NO_CACHE)
        if(NOT binutils_as)
            fail("BINUTILS '${binutils}' must contain an executable named as")
        endif()
        flag_path(binutils "${binutils}/")
        string(APPEND c_flags " -B${binutils}")
        string(APPEND asm_flags " -B${binutils}")
        if(assembler STREQUAL "")
            set(assembler external)
        endif()
    endif()
    if(assembler STREQUAL "integrated")
        if(NOT preset_cc STREQUAL "clang")
            fail("AS=integrated requires Clang; GCC uses an external assembler")
        endif()
        string(APPEND c_flags " -fintegrated-as")
        string(APPEND asm_flags " -fintegrated-as")
    elseif(assembler STREQUAL "external")
        if(preset_cc STREQUAL "clang")
            string(APPEND c_flags " -fno-integrated-as")
            string(APPEND asm_flags " -fno-integrated-as")
        endif()
    elseif(NOT assembler STREQUAL "")
        fail("AS takes integrated or external, got '${assembler}'")
    endif()

    if(DEFINED arg_LD)
        if(preset_cc STREQUAL "gcc" AND arg_LD MATCHES "[/\\]")
            fail("GCC LD needs a linker name such as bfd or lld; use BINUTILS to set its search path")
        endif()
        flag_path(linker "${arg_LD}")
        string(REGEX REPLACE "(^| )-fuse-ld=[^ ]*" "" link_flags "${link_flags}")
        string(APPEND link_flags " -fuse-ld=${linker}")
    endif()
    if(DEFINED arg_CFLAGS)
        string(APPEND c_flags " ${arg_CFLAGS}")
    endif()
    if(DEFINED arg_ASMFLAGS)
        string(APPEND asm_flags " ${arg_ASMFLAGS}")
    endif()
    if(DEFINED arg_MARCH)
        if(NOT arg_MARCH MATCHES "^[A-Za-z0-9_.+-]+$")
            fail("MARCH needs an ISA name or profile, got '${arg_MARCH}'")
        endif()
        string(APPEND c_flags " -march=${arg_MARCH}")
        string(APPEND asm_flags " -march=${arg_MARCH}")
    endif()
    if(DEFINED arg_LDFLAGS)
        string(APPEND link_flags " ${arg_LDFLAGS}")
    endif()
    string(STRIP "${c_flags}" c_flags)
    string(STRIP "${asm_flags}" asm_flags)
    string(STRIP "${link_flags}" link_flags)
    list(APPEND definitions
        "-DCMAKE_C_FLAGS=${c_flags}"
        "-DCMAKE_ASM_FLAGS=${asm_flags}"
        "-DCMAKE_EXE_LINKER_FLAGS=${link_flags}"
    )
    set(${out} "${definitions}" PARENT_SCOPE)
endfunction()

set(configured FALSE)
macro(configure_preset)
    if(NOT configured)
        # Try the requested configure even when the availability summary lists a missing tool.
        set(unsupported "")
        if(NOT preset IN_LIST PRESETS_AVAILABLE)
            set(unsupported "${PRESET_PROBLEM_${preset}}")
            say("${preset}: ${unsupported}")
        endif()
        preset_value(${preset} binary_dir binaryDir)
        string(REPLACE "\${sourceDir}" "${ROOT_DIR}" binary_dir "${binary_dir}")
        string(REPLACE "\${presetName}" "${preset}" binary_dir "${binary_dir}")
        cmake_path(ABSOLUTE_PATH binary_dir BASE_DIRECTORY "${ROOT_DIR}" NORMALIZE)
        cmake_path(IS_PREFIX binary_dir "${ROOT_DIR}" NORMALIZE contains_root)
        if(binary_dir MATCHES "\\$[a-z]*{" OR contains_root)
            fail("preset '${preset}' has an unusable binaryDir '${binary_dir}'")
        endif()
        file(RELATIVE_PATH binary_dir_rel "${ROOT_DIR}" "${binary_dir}")
        preset_environment(${preset})
        preset_value(${preset} generator generator)
        set(verbose "")
        if(generator MATCHES "^Ninja")
            set(verbose -- -v)
        endif()
        configure_definitions(configure_args)
        # The record of the arguments of the last configure by this script. A cache newer than
        # the record means that another tool, such as Visual Studio, configured the tree since.
        set(record "${binary_dir}/build-driver.args")
        list(JOIN configure_args "\n" record_text)
        set(recorded_text "")
        if(EXISTS "${record}")
            file(READ "${record}" recorded_text)
        endif()
        if(
            NOT recorded_text STREQUAL record_text
            OR NOT EXISTS "${binary_dir}/CMakeFiles/cmake.check_cache"
            OR "${binary_dir}/CMakeCache.txt" IS_NEWER_THAN "${record}"
            OR "${ROOT_DIR}/CMakePresets.json" IS_NEWER_THAN "${binary_dir}/CMakeCache.txt"
            OR "${ROOT_DIR}/CMakeLists.txt" IS_NEWER_THAN "${binary_dir}/CMakeCache.txt"
        )
            file(REMOVE "${record}")
            execute_process(
                COMMAND "${CMAKE_COMMAND}" --preset ${preset} ${configure_args}
                    --log-level=NOTICE
                WORKING_DIRECTORY "${ROOT_DIR}"
                OUTPUT_VARIABLE configure_log
                ERROR_VARIABLE configure_log
                RESULT_VARIABLE result
            )
            set(preset_dump_regex
                "(^|\n)(Preset CMake variables|Preset environment variables):\n\n([^\n]+\n)*\n"
            )
            set(status_line_regex
                "(^|\n)-- (Configuring done|Generating done|Build files have been written to)[^\n]*"
            )
            string(REGEX REPLACE "${preset_dump_regex}" "\\1" configure_log "${configure_log}")
            string(REGEX REPLACE "${status_line_regex}" "" configure_log "${configure_log}")
            string(STRIP "${configure_log}" configure_log)
            if(NOT configure_log STREQUAL "")
                echo_line("${configure_log}")
            endif()
            if(NOT result EQUAL 0)
                failure_cause(cause "${configure_log}")
                if(NOT unsupported STREQUAL "")
                    string(CONCAT text
                        "${preset} is not supported here: ${unsupported}${cause}\n"
                        "=> '${BUILD_SCRIPT} doctor ${preset}' names what this host lacks"
                    )
                    fail("${text}")
                endif()
                fail("configuring ${preset} failed${cause}")
            endif()
            file(WRITE "${record}" "${record_text}")
        endif()
        cache_entry(sanitize_ok SANITIZE_OK)
        if(DEFINED arg_TARGET)
            cache_entry(skipped SKIPPED_PROGRAMS)
            foreach(entry IN LISTS skipped)
                string(FIND "${entry}" "${arg_TARGET}: " position)
                if(position EQUAL 0)
                    string(REPLACE "${arg_TARGET}: " "" reason "${entry}")
                    fail("${preset} does not build ${arg_TARGET}: it ${reason}")
                endif()
            endforeach()
        endif()
        set(configured TRUE)
    endif()
endmacro()

macro(build_config config word)
    set(build_options --parallel ${arg_JOBS})
    if(DEFINED target_name)
        list(APPEND build_options --target ${target_name} program_manifest)
    endif()
    # The output goes to the terminal as it comes, and the copy names the cause of a failure.
    execute_process(
        COMMAND "${CMAKE_COMMAND}" --build "${binary_dir}" --config ${config} ${build_options}
            ${verbose}
        OUTPUT_VARIABLE build_log
        ERROR_VARIABLE build_log
        ECHO_OUTPUT_VARIABLE
        ECHO_ERROR_VARIABLE
        RESULT_VARIABLE result
    )
    if(NOT result EQUAL 0)
        failure_cause(cause "${build_log}")
        fail("building ${preset} (${word}) failed${cause}")
    endif()
endmacro()

foreach(command IN LISTS commands)
    if(command IN_LIST config_words)
        configure_preset()
        list(FIND config_words "${command}" index)
        list(GET CONFIGS ${index} config)
        set(label "${command}")
        if(config STREQUAL "Sanitize")
            set(label "sanitize (${sanitize})")
            if(NOT sanitize_ok AND sanitize_requested)
                fail("${preset} cannot link -fsanitize=${sanitize}, so it has no sanitize build")
            elseif(NOT sanitize_ok)
                say("${label}: skipped, ${preset} cannot link -fsanitize=${sanitize}")
                continue()
            endif()
        endif()
        build_config(${config} ${command})
        file(GLOB_RECURSE programs
            LIST_DIRECTORIES false
            "${ROOT_DIR}/bin/${preset}/${command}/*"
        )
        list(FILTER programs EXCLUDE REGEX "${NOT_PROGRAMS}")
        list(LENGTH programs program_count)
        count_text(programs_text ${program_count} program programs)
        say("${label}: ${programs_text} in bin/${preset}/${command}/")
    elseif(command STREQUAL "bare-build")
        build_bare_metal()
    elseif(command STREQUAL "doctor")
        doctor_command()
    elseif(command STREQUAL "clean")
        file(GLOB trees LIST_DIRECTORIES true "${ROOT_DIR}/build" "${ROOT_DIR}/build/*")
        foreach(tree IN LISTS trees)
            if(EXISTS "${tree}/CMakeCache.txt")
                foreach(config IN LISTS CONFIGS)
                    execute_process(
                        COMMAND "${CMAKE_COMMAND}" --build "${tree}" --config ${config}
                            --target clean
                        OUTPUT_QUIET
                        ERROR_QUIET
                    )
                endforeach()
                file(RELATIVE_PATH tree_rel "${ROOT_DIR}" "${tree}")
                say("clean: removed the build products of ${tree_rel}/")
            endif()
        endforeach()
        file(REMOVE_RECURSE "${ROOT_DIR}/bin")
        say("clean: removed bin/")
    elseif(command STREQUAL "distclean")
        file(REMOVE_RECURSE "${ROOT_DIR}/bin" "${ROOT_DIR}/build")
        say("distclean: removed bin/ and build/")
    else()
        message(FATAL_ERROR "internal error: unhandled command '${command}'")
    endif()
endforeach()

if(configured)
    foreach(word IN LISTS config_words)
        file(GLOB_RECURSE leftovers "${ROOT_DIR}/bin/${preset}/${word}/*")
        if(leftovers STREQUAL "" AND IS_DIRECTORY "${ROOT_DIR}/bin/${preset}/${word}")
            file(REMOVE_RECURSE "${ROOT_DIR}/bin/${preset}/${word}")
        endif()
    endforeach()
endif()
