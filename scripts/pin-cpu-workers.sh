#!/usr/bin/env bash
# pin-cpu-workers.sh - Pin Slurm workers and daemons to host CPU cores
#
# Maps Intel hybrid (P+E core) hosts:
#   - CPU workers c1..c4 each get one P-core (highest max MHz),
#     including all of that core's hardware threads.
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
if [[ ! "$P_WORKERS" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: P_WORKERS must be a positive integer." >&2
    exit 1
fi

# Detect cores: a physical core is a P-core if its max MHz equals the
# highest max MHz on the system.
topology=$(LC_ALL=C lscpu --online --parse=CPU,SOCKET,CORE,MAXMHZ)
core_sets=$(awk -F, '
    /^#/ { next }
    $1 !~ /^[0-9]+$/ || $2 == "" || $3 == "" || $4 + 0 <= 0 { invalid = 1; next }
    {
        core = $2 "," $3
        cpus[core] = (core in cpus ? cpus[core] "," : "") $1
        if ($4 + 0 > mhz[core])
            mhz[core] = $4 + 0
        if ($4 + 0 > max_mhz)
            max_mhz = $4 + 0
    }
    END {
        if (!invalid)
            for (core in cpus)
                print (mhz[core] == max_mhz ? "P" : "E"), cpus[core]
    }
' <<< "$topology" | sort -k2,2n)

p_cores=() e_cores=()
while read -r kind cpus; do
    if [ "$kind" = P ]; then
        p_cores+=("$cpus")
    elif [ "$kind" = E ]; then
        e_cores+=("$cpus")
    fi
done <<< "$core_sets"

if [ "${#p_cores[@]}" -eq 0 ] || [ "${#e_cores[@]}" -eq 0 ]; then
    echo "Skipping CPU pinning: no P-core and E-core split detected."
    exit 0
fi

echo "Detected P-core CPU sets: ${p_cores[*]}"
echo "Detected E-core CPU sets: ${e_cores[*]}"

# Validate all worker assignments before applying any cpuset updates.
workers=()
for ((worker = 1; worker <= P_WORKERS; worker++)); do
    container="slurm-cpu-worker-$worker"
    if ! docker inspect "$container" >/dev/null 2>&1; then
        continue
    fi
    if [ "$worker" -gt "${#p_cores[@]}" ]; then
        echo "Error: no P-core available for $container (${#p_cores[@]} detected)." >&2
        exit 1
    fi
    workers+=("$worker")
done

changed=""
for worker in "${workers[@]}"; do
    container="slurm-cpu-worker-$worker"
    cpus="${p_cores[worker - 1]}"
    cur=$(docker inspect -f '{{.HostConfig.CpusetCpus}}' "$container")
    if [ "$cur" != "$cpus" ]; then
        docker update --cpuset-cpus="$cpus" "$container" >/dev/null
        changed+="$container "
        echo "$container -> CPUs $cpus (restarting)"
    else
        echo "$container already pinned to CPUs $cpus"
    fi
done

# ---- Control plane: E-cores only ----
E_LIST=$(IFS=,; echo "${e_cores[*]}")
for c in slurmctld slurmdbd slurmrestd mysql; do
    if docker inspect "$c" >/dev/null 2>&1; then
        cur=$(docker inspect -f '{{.HostConfig.CpusetCpus}}' "$c")
        if [ "$cur" != "$E_LIST" ]; then
            docker update --cpuset-cpus="$E_LIST" "$c" >/dev/null
            echo "$c -> CPUs $E_LIST"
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
    ALL_CPUS=$(awk -F, '$1 ~ /^[0-9]+$/ { print $1 }' <<< "$topology" | paste -sd, -)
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
