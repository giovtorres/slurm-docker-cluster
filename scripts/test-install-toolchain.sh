#!/usr/bin/env bash
set -euo pipefail

fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export fixture

mkdir -p "$fixture"/{gcc,openmpi}/bin
touch "$fixture/gcc/15.2.0.lua" "$fixture/gcc/bin/gcc" "$fixture/openmpi/bin/mpicxx"
chmod +x "$fixture/gcc/bin/gcc" "$fixture/openmpi/bin/mpicxx"

docker() {
    env "$5" "$7" bash -s
}

spack() {
    case "$*" in
        'find --format {hash} gcc@=15.2.0 languages=c,c++,fortran') echo gcc ;;
        'find --format {hash} openmpi@=5.0.8 schedulers=slurm %/gcc') echo openmpi ;;
        'module lmod find --full-path /gcc') echo "$fixture/gcc/15.2.0.lua" ;;
        'module lmod find --full-path /openmpi')
            [[ -f "$fixture/openmpi/5.0.8.lua" ]] || return 1
            echo "$fixture/openmpi/5.0.8.lua"
            ;;
        'module lmod refresh -y /openmpi') touch "$fixture/openmpi/5.0.8.lua" ;;
        'location -i /gcc') echo "$fixture/gcc" ;;
        'location -i /openmpi') echo "$fixture/openmpi" ;;
        *) echo "Unexpected Spack command: $*" >&2; return 1 ;;
    esac
}

module() {
    [[ "$*" == 'load gcc/15.2.0 openmpi/5.0.8' ]] &&
        [[ -f "$fixture/openmpi/5.0.8.lua" ]] || return 1
    export PATH="$fixture/gcc/bin:$fixture/openmpi/bin:$PATH"
}

export -f docker spack module
GCC_VERSION=15.2.0 OPENMPI_VERSION=5.0.8 bash "$(dirname "$0")/install-toolchain.sh"
echo "Toolchain installer recovered the missing Open MPI module."
