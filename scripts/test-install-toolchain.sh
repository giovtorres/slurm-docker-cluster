#!/usr/bin/env bash
set -euo pipefail

fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export fixture

mkdir -p "$fixture"/{gcc,openmpi}/bin
touch "$fixture/gcc/15.2.0.lua"
printf '#!/usr/bin/env bash\necho fixture\n' > "$fixture/gcc/bin/gcc"
cp "$fixture/gcc/bin/gcc" "$fixture/openmpi/bin/mpicxx"
chmod +x "$fixture/gcc/bin/gcc" "$fixture/openmpi/bin/mpicxx"

docker() {
    case "$*" in
        'exec controller getent hosts github.com') ;;
        'exec -i '*) env "$4" "$6" "$8" "${10}" bash -s ;;
        *) return 1 ;;
    esac
}

spack() {
    case "$*" in
        'info gcc'|'external find '*) ;;
        'find --format {name}@{version} gcc@15.2.0') echo gcc@15.2.0 ;;
        'find --format {name}@{version} openmpi@5.0.8 %gcc@15.2.0') echo openmpi@5.0.8 ;;
        'find --format {hash} gcc@=15.2.0') echo gcchash ;;
        'find --format {hash} openmpi@=5.0.8 %gcc@=15.2.0') echo mpihash ;;
        'module lmod find /gcchash') echo gcc/15.2.0 ;;
        'module lmod find /mpihash')
            [[ -f "$fixture/openmpi/5.0.8.lua" ]] || return 1
            echo openmpi/5.0.8
            ;;
        'module lmod refresh -y /mpihash') touch "$fixture/openmpi/5.0.8.lua" ;;
        *) echo "Unexpected Spack command: $*" >&2; return 1 ;;
    esac
}

module() {
    [[ "$*" == 'load gcc/15.2.0 openmpi/5.0.8' ]] &&
        [[ -f "$fixture/openmpi/5.0.8.lua" ]] || return 1
    export PATH="$fixture/gcc/bin:$fixture/openmpi/bin:$PATH"
}

export -f docker spack module
BUILD_CONTAINER=controller GCC_VERSION=15.2.0 OPENMPI_VERSION=5.0.8 bash "$(dirname "$0")/install-toolchain.sh"
echo "Toolchain installer recovered the missing Open MPI module."
