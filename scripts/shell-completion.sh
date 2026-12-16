# Source from Bash or Zsh. Each source adds that checkout to this shell session.
if [ -n "${ZSH_VERSION-}" ]; then
    eval '_project_completion_source=${(%):-%x}'
elif [ -n "${BASH_VERSION-}" ]; then
    _project_completion_source=${BASH_SOURCE[0]}
else
    return
fi
typeset -a _project_completion_roots
_project_completion_root=$(CDPATH='' cd -- "$(dirname -- "$_project_completion_source")/.." >/dev/null && pwd -P)
_project_completion_roots+=("$_project_completion_root")
unset _project_completion_source

_project_completion_build_dir()
{
    local command_path=$1 directory
    case "$command_path" in
        */*) ;;
        *) command_path=$(command -v "$command_path") || return 1 ;;
    esac
    directory=$(CDPATH='' cd -- "$(dirname -- "$command_path")" >/dev/null && pwd -P) || return 1
    local root
    for root in "${_project_completion_roots[@]}"; do
        if [ "$directory" = "$root" ] && [ -f "$directory/build.cmake" ]; then
            printf '%s\n' "$directory"
            return
        fi
    done
    return 1
}

_project_completion_make_dir()
{
    local directory destination root
    directory=$(pwd -P)
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -C|--directory)
                shift
                [ "$#" -gt 0 ] || return 1
                destination=$1
                ;;
            -C?*) destination=${1#-C} ;;
            --directory=*) destination=${1#*=} ;;
            -f|-f?*|--file*|--makefile*) return 1 ;;
            *) shift; continue ;;
        esac
        directory=$(CDPATH='' cd -- "$directory" >/dev/null && CDPATH='' cd -- "$destination" >/dev/null && pwd -P) || return 1
        shift
    done
    for root in "${_project_completion_roots[@]}"; do
        if { [ "$directory" = "$root" ] || [ "$directory" = "$root/linux" ]; } &&
            [ -f "$directory/Makefile" ]; then
            printf '%s\n' "$directory"
            return
        fi
    done
    return 1
}

_project_completion_candidates()
{
    local launcher=$1 directory=$2 fragment=$3
    if [ "$launcher" = make ]; then
        MAKEFLAGS='' MFLAGS='' MAKEFILES='' command make --no-print-directory -s -C "$directory" \
            completion-list PROFILE=debug CROSS_COMPILE= LLVM=0 2>/dev/null |
            awk -v prefix="$fragment" 'index($0, prefix) == 1'
    else
        "$directory/build.sh" --completion-list "$fragment" 2>/dev/null
    fi
}

_project_completion_path_option()
{
    case "$1" in
        BARE_SOURCE|BARE_OUTPUT|BINUTILS|SYSROOT|KDIR|WSL_DIR|VCTOOLS|WINSDK) return 0 ;;
        *) return 1 ;;
    esac
}

_project_completion_flag_key()
{
    case "$1" in
        --target) printf 'TARGET\n' ;;
        --profile) printf 'PROFILE\n' ;;
        --mode) printf 'BARE_MODE\n' ;;
        --addr-mode) printf 'BARE_ADDR_MODE\n' ;;
        --load-address) printf 'BARE_LOAD_ADDRESS\n' ;;
        *) return 1 ;;
    esac
}

_project_completion_flag_path()
{
    case "$1" in
        --source|--output|-o|--sysroot) return 0 ;;
        *) return 1 ;;
    esac
}

if [ -n "${ZSH_VERSION-}" ]; then
    if ! type compdef >/dev/null 2>&1; then
        autoload -Uz compinit
        compinit -D
    fi

    # The Zsh completion widget supplies words, CURRENT and PREFIX.
    # shellcheck disable=SC2154
    _project_zsh_completion()
    {
        local launcher=${words[1]##*/} directory fragment=$PREFIX prev='' flag_key=''
        if (( CURRENT > 2 )); then
            prev=${words[CURRENT-1]}
        fi
        if [ "$launcher" = make ]; then
            local index
            local -a prior=()
            for ((index = 2; index < CURRENT; index++)); do
                prior+=("${words[index]}")
            done
            directory=$(_project_completion_make_dir "${prior[@]}") || { _make; return; }
        else
            directory=$(_project_completion_build_dir "${words[1]}") || { _files; return; }
        fi
        if _project_completion_flag_path "$prev"; then
            _files
            return
        fi
        if flag_key=$(_project_completion_flag_key "$prev"); then
            local candidate
            local -a candidates
            while IFS= read -r candidate; do
                candidates+=("${candidate#*=}")
            done < <(_project_completion_candidates "$launcher" "$directory" "${flag_key}=${fragment}")
            compadd -- "${candidates[@]}"
            return
        fi
        if [[ "$fragment" = *=* ]] && _project_completion_path_option "${fragment%%=*}"; then
            compset -P '*='
            _files
            return
        fi
        local candidate
        local -a candidates
        while IFS= read -r candidate; do
            candidates+=("$candidate")
        done < <(_project_completion_candidates "$launcher" "$directory" "$fragment")
        compadd -- "${candidates[@]}"
    }
    if [ -f "$_project_completion_root/build.cmake" ]; then
        compdef _project_zsh_completion build.sh ./build.sh
    else
        compdef _project_zsh_completion make
    fi
else
    _project_bash_completion()
    {
        local launcher=${1##*/} fragment=$2 directory equals_prefix='' key='' prev='' flag_key=''
        COMPREPLY=()
        if (( COMP_CWORD >= 2 )); then
            prev=${COMP_WORDS[COMP_CWORD-1]}
        fi
        if [ "$launcher" = make ]; then
            directory=$(_project_completion_make_dir "${COMP_WORDS[@]:1:COMP_CWORD-1}") ||
                { if declare -F _make >/dev/null; then _make "$@"; fi; return; }
        else
            directory=$(_project_completion_build_dir "$1") || return
        fi

        if _project_completion_flag_path "$prev"; then
            while IFS= read -r candidate; do
                COMPREPLY+=("$candidate")
            done < <(compgen -f -- "$fragment")
            compopt -o filenames 2>/dev/null || :
            return
        fi
        if flag_key=$(_project_completion_flag_key "$prev"); then
            while IFS= read -r candidate; do
                COMPREPLY+=("${candidate#*=}")
            done < <(_project_completion_candidates "$launcher" "$directory" "${flag_key}=${fragment}")
            return
        fi

        if [ "$fragment" = = ] && (( COMP_CWORD >= 2 )); then
            equals_prefix=${COMP_WORDS[COMP_CWORD-1]}
        elif (( COMP_CWORD >= 3 )) && [ "${COMP_WORDS[COMP_CWORD-1]}" = = ]; then
            equals_prefix=${COMP_WORDS[COMP_CWORD-2]}=
        fi
        fragment=$equals_prefix$fragment
        key=${fragment%%=*}
        local candidate
        if [[ "$fragment" = *=* ]] && _project_completion_path_option "$key"; then
            while IFS= read -r candidate; do
                candidate=$key=$candidate
                COMPREPLY+=("${candidate#"$equals_prefix"}")
            done < <(compgen -f -- "${fragment#*=}")
            compopt -o filenames 2>/dev/null || :
        else
            while IFS= read -r candidate; do
                COMPREPLY+=("${candidate#"$equals_prefix"}")
            done < <(_project_completion_candidates "$launcher" "$directory" "$fragment")
            if (( ${#COMPREPLY[@]} == 1 )) && [[ "${COMPREPLY[0]}" = *= ]]; then
                compopt -o nospace 2>/dev/null || :
            fi
        fi
    }
    if [ -f "$_project_completion_root/build.cmake" ]; then
        complete -o default -F _project_bash_completion build.sh ./build.sh
    else
        complete -o default -F _project_bash_completion make
    fi
fi
_project_run_flags='--native --qemu-user --bare --system --test --arch --debug --debugger --sysroot --cpu --mode --qemu --accel --memory --graphics --machine --kernel --disk --initrd --firmware --kernel-args --ssh-port --virtualization --qemu-arg --connect --socket --gdb-port --profile --filter --wsl --wsl-distro --wsl-dir'
_project_run_modes='kernel hypervisor secure machine user ring0 ring3 el3 el2 el1 el0 m hs s u'
_project_run_arches='x86_64 aarch64 riscv32 riscv64'
_project_run_accels='tcg kvm hvf whpx'
_project_run_profiles='debug sanitize release'

if command -v register-python-argcomplete >/dev/null 2>&1; then
    _project_completion_shell=bash
    if [ -n "${ZSH_VERSION-}" ]; then
        _project_completion_shell=zsh
    fi
    for _project_cli in run.py tools.py; do
        if [ -x "$_project_completion_root/scripts/$_project_cli" ]; then
            eval "$(register-python-argcomplete --shell "$_project_completion_shell" "./scripts/$_project_cli")"
            eval "$(register-python-argcomplete --shell "$_project_completion_shell" "scripts/$_project_cli")"
        fi
    done
    unset _project_cli _project_completion_shell
elif [ -n "${ZSH_VERSION-}" ]; then
    _project_run_zsh_completion()
    {
        local prev=${words[CURRENT-1]}
        case "$prev" in
            --mode) compadd -- ${(z)_project_run_modes}; return ;;
            --arch) compadd -- ${(z)_project_run_arches}; return ;;
            --accel) compadd -- ${(z)_project_run_accels}; return ;;
            --profile) compadd -- ${(z)_project_run_profiles}; return ;;
        esac
        if [[ "$PREFIX" == -* ]]; then
            compadd -- ${(z)_project_run_flags}
        else
            _files
        fi
    }
    compdef _project_run_zsh_completion ./scripts/run.py scripts/run.py ./debug.sh debug.sh ./build-debug.sh build-debug.sh ./scripts/build_debug.py scripts/build_debug.py
else
    _project_run_bash_completion()
    {
        local cur=${COMP_WORDS[COMP_CWORD]} prev=${COMP_WORDS[COMP_CWORD-1]}
        case "$prev" in
            --mode) mapfile -t COMPREPLY < <(compgen -W "$_project_run_modes" -- "$cur"); return ;;
            --arch) mapfile -t COMPREPLY < <(compgen -W "$_project_run_arches" -- "$cur"); return ;;
            --accel) mapfile -t COMPREPLY < <(compgen -W "$_project_run_accels" -- "$cur"); return ;;
            --profile) mapfile -t COMPREPLY < <(compgen -W "$_project_run_profiles" -- "$cur"); return ;;
        esac
        if [[ "$cur" == -* ]]; then
            mapfile -t COMPREPLY < <(compgen -W "$_project_run_flags" -- "$cur")
        else
            mapfile -t COMPREPLY < <(compgen -f -- "$cur")
            compopt -o filenames 2>/dev/null || :
        fi
    }
    complete -o default -F _project_run_bash_completion ./scripts/run.py scripts/run.py ./debug.sh debug.sh ./build-debug.sh build-debug.sh ./scripts/build_debug.py scripts/build_debug.py
fi
unset _project_completion_root
