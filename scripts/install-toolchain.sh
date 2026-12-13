#!/usr/bin/env bash
# Install the optional GCC and Open MPI toolchain in the shared Spack volume.
set -euo pipefail

GCC_VERSION="${GCC_VERSION:-15.2.0}"
OPENMPI_VERSION="${OPENMPI_VERSION:-5.0.8}"

docker compose exec -T \
    -e GCC_VERSION="$GCC_VERSION" \
    -e OPENMPI_VERSION="$OPENMPI_VERSION" \
    slurmctld bash -ls <<'INSTALL'
set -euo pipefail

ensure_installed() {
    local spec="$1" external="$2" hashes

    if ! hashes=$(spack find --format '{hash}' "$spec" 2>/dev/null) || [[ -z "$hashes" ]]; then
        spack external find "$external" >&2 || return
        spack install "$spec" >&2 || return
        hashes=$(spack find --format '{hash}' "$spec") || return
    fi

    # Keep the identity of the selected install when building and loading.
    local hash=${hashes%%$'\n'*}
    if [[ ! "$hash" =~ ^[a-z0-9]+$ ]]; then
        echo "Error: Spack did not return an installed hash for $spec." >&2
        return 1
    fi
    printf '/%s\n' "$hash"
}

gcc_hash=$(ensure_installed "gcc@=$GCC_VERSION languages=c,c++,fortran" gcc)
mpi_hash=$(ensure_installed "openmpi@=$OPENMPI_VERSION schedulers=slurm %$gcc_hash" slurm)

modules=()
for hash in "$gcc_hash" "$mpi_hash"; do
    if ! path=$(spack module lmod find --full-path "$hash" 2>/dev/null); then
        spack module lmod refresh -y "$hash"
        path=$(spack module lmod find --full-path "$hash")
    fi
    package=${path%/*}
    name=${path##*/}
    modules+=("${package##*/}/${name%.lua}")
done
module load "${modules[@]}"

gcc_prefix=$(spack location -i "$gcc_hash")
mpi_prefix=$(spack location -i "$mpi_hash")
if [[ "$(command -v gcc)" != "$gcc_prefix/bin/gcc" ||
      "$(command -v mpicxx)" != "$mpi_prefix/bin/mpicxx" ]]; then
    echo "Error: the loaded modules do not match the installed toolchain." >&2
    exit 1
fi

printf 'Load the installed toolchain with:\n  module load %s %s\n' "${modules[@]}"
INSTALL
