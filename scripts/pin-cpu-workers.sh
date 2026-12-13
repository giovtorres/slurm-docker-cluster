#!/usr/bin/env bash
# pin-cpu-workers.sh - Pin Slurm workers and daemons to host CPU cores
#
# Maps Intel hybrid (P+E core) hosts:
#   - P-cores (highest max MHz) go exclusively to CPU workers c1..c4,
#     one worker per physical core, both HT threads each.
#   - E-cores host the control plane (slurmctld, slurmdbd, slurmrestd,
#     mysql) and your interactive root shell via SSH.
#     P-cores are never used by the shell or daemons.
#   - The GPU worker is not pinned to E-cores; see the comment on its
#     pinning block below.
#
# Pinning is done with `docker update`, which persists across container
# restarts and reboots but is lost when a container is recreated
# (docker compose up --force-recreate). The Makefile `up` target calls
# this script so recreation is covered too.

set -euo pipefail

P_WORKERS=${P_WORKERS:-4}

# Detect cores: a physical core is a P-core if its max MHz equals the
# highest max MHz on the system.
mapfile -t CORE_MAX_MHZ < <(lscpu -p=CORE,MAXMHZ | grep -v '^#' | awk -F, '{if ($2 > m[$1]) m[$1]=$2} END {for (c in m) print c, m[c]}' | sort -n)
MAX_MHZ=$(awk '{print $2}' <<<"${CORE_MAX_MHZ[@]}" | sort -n | tail -1)

p_cpus=() e_cpus=()
for entry in "${CORE_MAX_MHZ[@]}"; do
    core=${entry% *}
    mhz=${entry#* }
    mapfile -t cpus < <(lscpu -p=CPU,CORE | grep -v '^#' | awk -F, -v c="$core" '$2 == c {print $1}')
    if (( $(printf '%.0f' "$mhz") >= $(printf '%.0f' "$MAX_MHZ") )); then
        p_cpus+=("${cpus[@]}")
    else
        e_cpus+=("${cpus[@]}")
    fi
done

echo "Detected P-core CPUs: ${p_cpus[*]}"
echo "Detected E-core CPUs: ${e_cpus[*]}"

if [ "${#p_cpus[@]}" -lt "$P_WORKERS" ]; then
    echo "Warning: fewer P-cores (${#p_cpus[@]}) than requested workers ($P_WORKERS)" >&2
fi

# Sanity: P and E cpus must not overlap.
if [ -n "$(comm -12 <(printf '%s\n' "${p_cpus[@]}" | sort) <(printf '%s\n' "${e_cpus[@]}" | sort))" ]; then
    echo "Error: P/E core detection produced overlapping CPU lists" >&2
    exit 1
fi

# ---- CPU workers: one per P-core, all HT threads of that core ----
# Group the P-core CPUs (2 per core on HT parts) into consecutive pairs.
changed=""
i=0
for worker in $(seq 1 "$P_WORKERS"); do
    cpus="${p_cpus[$((i * 2))]}"
    if [ -n "${p_cpus[$((i * 2 + 1))]:-}" ]; then
        cpus+=",$(printf '%s' "${p_cpus[$((i * 2 + 1))]}")"
    fi
    if docker inspect "slurm-cpu-worker-$worker" >/dev/null 2>&1; then
        cur=$(docker inspect -f '{{.HostConfig.CpusetCpus}}' "slurm-cpu-worker-$worker")
        if [ "$cur" != "$cpus" ]; then
            docker update --cpuset-cpus="$cpus" "slurm-cpu-worker-$worker" >/dev/null
            changed+="slurm-cpu-worker-$worker "
            echo "slurm-cpu-worker-$worker -> CPUs $cpus (restarting)"
        else
            echo "slurm-cpu-worker-$worker already pinned to CPUs $cpus"
        fi
    fi
    i=$((i + 1))
done

# ---- Control plane: E-cores only ----
E_LIST=$(IFS=,; echo "${e_cpus[*]}")
for c in slurmctld slurmdbd slurmrestd mysql; do
    if docker inspect "$c" >/dev/null 2>&1; then
        cur=$(docker inspect -f '{{.HostConfig.CpusetCpus}}' "$c")
        if [ "$cur" != "$E_LIST" ]; then
            docker update --cpuset-cpus="$E_LIST" "$c" >/dev/null
            echo "$c -> CPUs $E_LIST"
            case $c in slurm-gpu-worker-*) changed+="$c ";;
            esac
        fi
    fi
done

# ---- GPU worker: all CPUs ----
# Must NOT be pinned to a cpuset that excludes low-numbered CPUs (e.g.
# E-cores 8-11). Slurm's task binding maps the job's first allocated CPU
# to physical CPU 0; if the slurmd cpuset excludes it, sched_setaffinity
# fails and every job dies with "Slurmd could not execve job". The GPU
# worker therefore gets the full CPU set and may share P-cores with the
# CPU workers.
if docker inspect "slurm-gpu-worker-1" >/dev/null 2>&1; then
    ALL_CPUS="0-$(( $(nproc) - 1 ))"
    cur=$(docker inspect -f '{{.HostConfig.CpusetCpus}}' "slurm-gpu-worker-1")
    if [ "$cur" != "$ALL_CPUS" ]; then
        docker update --cpuset-cpus="$ALL_CPUS" "slurm-gpu-worker-1" >/dev/null
        changed+="slurm-gpu-worker-1 "
        echo "slurm-gpu-worker-1 -> CPUs $ALL_CPUS (restarting)"
    else
        echo "slurm-gpu-worker-1 already pinned to CPUs $ALL_CPUS"
    fi
fi

# ---- Restart compute workers whose cpuset changed ----
# slurmd must restart to re-detect its CPU set, and stale dynamic node
# registrations must be deleted first or the count change is rejected.
if [ -n "$changed" ]; then
    if docker inspect slurmctld >/dev/null 2>&1; then
        nodes=$(
            for c in $changed; do
                case $c in
                    slurm-cpu-worker-*) echo "c${c##*cpu-worker-}";;
                    slurm-gpu-worker-*) echo "g${c##*gpu-worker-}";;
                esac
            done | paste -sd, -
        )
        docker exec slurmctld scontrol delete nodename="$nodes" 2>/dev/null || true
    fi
    # shellcheck disable=SC2086
    docker restart $changed >/dev/null
    echo "Restarted workers: $changed"
fi

echo "CPU pinning applied."
