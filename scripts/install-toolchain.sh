#!/usr/bin/env bash
# install-toolchain.sh - Install GCC (with OpenMP) and Open MPI 5 via Spack
#
# Installs into the shared /opt/spack volume and generates Lmod modulefiles
# under /opt/spack/modules, immediately visible on slurmctld and all workers.
#
# Usage:
#   ./scripts/install-toolchain.sh
#   GCC_VERSION=15.2.0 OPENMPI_VERSION=5.0.8 ./scripts/install-toolchain.sh
#
# Safe to re-run: skips specs that are already installed in /opt/spack.

set -euo pipefail

GCC_VERSION="${GCC_VERSION:-15.2.0}"
OPENMPI_VERSION="${OPENMPI_VERSION:-5.0.8}"
GCC_SPEC="${GCC_SPEC:-gcc@${GCC_VERSION}~bootstrap}"
OPENMPI_SPEC="${OPENMPI_SPEC:-openmpi@${OPENMPI_VERSION} +internal-pmix +internal-hwloc +internal-libevent schedulers=slurm %gcc@${GCC_VERSION}}"

# Pick the fastest running container that mounts /opt/spack:
# slurm-gpu-worker-1 has access to all host CPUs (P+E cores), while
# slurmctld is pinned to E-cores only by pin-cpu-workers.sh.
if [ -n "${BUILD_CONTAINER:-}" ]; then
    CONTAINER="$BUILD_CONTAINER"
elif docker ps --format '{{.Names}}' | grep -qx 'slurm-gpu-worker-1'; then
    CONTAINER="slurm-gpu-worker-1"
elif docker ps --format '{{.Names}}' | grep -qx 'slurmctld'; then
    CONTAINER="slurmctld"
else
    echo "Error: no running slurmctld or slurm-gpu-worker-1 container found. Run 'make up' first." >&2
    exit 1
fi

echo "Using container: ${CONTAINER}"

# Quick DNS sanity check (containers started before host networking can have stale resolv.conf)
if ! docker exec "$CONTAINER" getent hosts github.com >/dev/null 2>&1; then
    echo "Error: DNS resolution failed inside ${CONTAINER} (cannot resolve github.com)." >&2
    echo "Try restarting the cluster containers: docker compose restart" >&2
    exit 1
fi

docker exec -i \
    -e GCC_VERSION="$GCC_VERSION" \
    -e OPENMPI_VERSION="$OPENMPI_VERSION" \
    -e GCC_SPEC="$GCC_SPEC" \
    -e OPENMPI_SPEC="$OPENMPI_SPEC" \
    "$CONTAINER" bash -ls << 'EOF'
set -euo pipefail

JOBS="${BUILD_JOBS:-$(nproc)}"
echo "Build parallelism: -j ${JOBS}"

# Ensure Spack builtin package repository is intact (recover from partial clones)
if ! spack info gcc >/dev/null 2>&1; then
    echo "Initializing Spack builtin package repository..."
    rm -rf /root/.spack/package_repos
fi

# Register system externals so Spack reuses container Slurm, GCC, and build tools
echo "Detecting system externals..."
spack external find --not-buildable slurm >/dev/null 2>&1 || true
spack external find gcc gmake perl tar xz bzip2 findutils gawk openssh >/dev/null 2>&1 || true

# 1. Install GCC (includes OpenMP / libgomp)
if spack find --format '{name}@{version}' "gcc@${GCC_VERSION}" 2>/dev/null | grep -qx "gcc@${GCC_VERSION}"; then
    echo "GCC ${GCC_VERSION} is already installed — skipping."
else
    echo "Installing ${GCC_SPEC}..."
    spack install -j "$JOBS" $GCC_SPEC
fi

# 2. Install Open MPI 5 built with the new GCC and Slurm integration
if spack find --format '{name}@{version}' "openmpi@${OPENMPI_VERSION} %gcc@${GCC_VERSION}" 2>/dev/null | grep -qx "openmpi@${OPENMPI_VERSION}"; then
    echo "Open MPI ${OPENMPI_VERSION} (%gcc@${GCC_VERSION}) is already installed — skipping."
else
    echo "Installing ${OPENMPI_SPEC}..."
    spack install -j "$JOBS" $OPENMPI_SPEC
fi

modules=()
for spec in "gcc@=${GCC_VERSION}" "openmpi@=${OPENMPI_VERSION} %gcc@=${GCC_VERSION}"; do
    hashes=$(spack find --format '{hash}' "$spec")
    hash="/${hashes%%$'\n'*}"
    if ! module_name=$(spack module lmod find "$hash" 2>/dev/null); then
        spack module lmod refresh -y "$hash"
        module_name=$(spack module lmod find "$hash")
    fi
    modules+=("$module_name")
done

echo ""
echo "Installed toolchain:"
module load "${modules[@]}"
gcc --version | head -n 1
mpicxx --version | head -n 1
echo ""
printf 'Load on any cluster node with:\n  module load %s %s\n' "${modules[@]}"
EOF
