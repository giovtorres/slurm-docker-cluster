# SLURM Job Examples

Five production-ready job scripts demonstrating key SLURM features.

## Overview

Each example is a complete, runnable SLURM job script. They progress from simple to advanced:

| # | File | Complexity | Use Case | Directives |
|---|------|-----------|----------|-----------|
| 1 | `01-simple-cpu-job.sh` | ⭐ | Single-threaded task | `--ntasks=1 --cpus-per-task=1` |
| 2 | `02-multicore-job.sh` | ⭐⭐ | Multi-threaded parallelism | `--cpus-per-task=4` |
| 3 | `03-gpu-job.sh` | ⭐⭐ | GPU allocation | `--gres=gpu:1` |
| 4 | `04-job-array.sh` | ⭐⭐ | Parameter sweep | `--array=1-10%2` |
| 5 | `05-multi-node-mpi.sh` | ⭐⭐⭐ | Distributed computing | `--nodes=2 --ntasks-per-node=2` |

## Running Examples

### Quick Start

Submit a job:
```bash
docker exec slurmctld sbatch examples/01-simple-cpu-job.sh
# Output: Submitted batch job 1
```

Monitor progress:
```bash
docker exec slurmctld squeue
# Shows job status (PENDING, RUNNING, COMPLETED)
```

View results (after job completes):
```bash
docker exec slurmctld cat slurm-*.out
# Shows job output
```

### Submit All Examples

```bash
docker exec slurmctld bash << 'EOF'
cd examples
for f in 0*.sh; do 
  echo "Submitting $f..."
  sbatch $f
done
EOF
```

Monitor all jobs:
```bash
docker exec slurmctld watch -n 2 "squeue; echo; echo 'Completed:'; sacct | tail -5"
```

---

## Example Details

### 1️⃣ Simple CPU Job

**File**: `01-simple-cpu-job.sh`  
**Complexity**: ⭐ Beginner  
**Run time**: < 5 seconds

**What it does:**
- Displays job information and system details
- Shows hostname and kernel info
- Runs Python hello world
- Demonstrates basic SBATCH directives

**Key directives:**
```bash
#SBATCH --job-name=simple-cpu
#SBATCH --nodes=1              # Single node
#SBATCH --ntasks=1             # One task
#SBATCH --cpus-per-task=1      # One CPU core
#SBATCH --mem=256M             # 256 MB memory
#SBATCH --time=00:05:00        # 5-minute limit
```

**What you'll learn:**
- Basic SBATCH syntax
- Job resource requests
- Output file handling
- Environment variables in jobs

**Expected output:**
```
========================================
Simple CPU Job - Example 1
========================================

Job Information:
  Job ID: 1
  Job Name: simple-cpu
  Hostname: c1
  CPUs Available: 1

System Information:
Linux c1 5.15.0 #1 SMP x86_64 GNU/Linux

Running Python hello world:
Python hello from c1
Job ID: 1

Job completed successfully.
```

**Run it:**
```bash
docker exec slurmctld sbatch examples/01-simple-cpu-job.sh
docker exec slurmctld cat slurm-*.out
```

---

### 2️⃣ Multi-Core Job

**File**: `02-multicore-job.sh`  
**Complexity**: ⭐⭐ Intermediate  
**Run time**: 10-15 seconds

**What it does:**
- Allocates 4 CPU cores to a single task
- Sets OpenMP thread count (`OMP_NUM_THREADS`)
- Spawns parallel background processes
- Shows thread utilization

**Key directives:**
```bash
#SBATCH --ntasks=1             # Single task (not 4 tasks!)
#SBATCH --cpus-per-task=4      # 4 cores to this single task
#SBATCH --mem=1G
```

**What you'll learn:**
- Difference between `--ntasks` and `--cpus-per-task`
- Setting thread environment variables
- Parallel computation in a single task
- Using background processes (`&` and `wait`)

**Key concept:**
```
--ntasks=1 --cpus-per-task=4
     ↓
One MPI process with 4 threads available (OpenMP, pthreads, etc.)

vs.

--ntasks=4 --cpus-per-task=1
     ↓
Four separate processes across all nodes
```

**Expected output:**
```
========================================
Multi-Core Job - Example 2
========================================

Job Configuration:
  Allocated CPUs: 4
  OMP Threads: 4
  Hostname: c1

Starting parallel computation (simulated)...

Spawning 4 parallel tasks...
  Task 1 starting on c1 (PID 42)
  Task 2 starting on c1 (PID 43)
  Task 3 starting on c1 (PID 44)
  Task 4 starting on c1 (PID 45)
  Task 1 completed
  Task 2 completed
  Task 3 completed
  Task 4 completed

All parallel tasks completed.
```

**Run it:**
```bash
docker exec slurmctld sbatch examples/02-multicore-job.sh
docker exec slurmctld cat slurm-*.out
```

---

### 3️⃣ GPU Job

**File**: `03-gpu-job.sh`  
**Complexity**: ⭐⭐ Intermediate  
**Run time**: 5 seconds

**What it does:**
- Requests GPU resource via `--gres=gpu:1`
- Shows GPU allocation variables
- Attempts to detect GPU hardware
- Works in both fake and real GPU modes

**Key directives:**
```bash
#SBATCH --gres=gpu:1           # Request 1 GPU resource
#SBATCH --cpus-per-task=2
#SBATCH --mem=2G
```

**What you'll learn:**
- Generic Resource (GRES) allocation syntax
- CUDA environment variables (`CUDA_VISIBLE_DEVICES`)
- Detecting GPU availability
- Fake vs. real GPU modes

**GPU Modes:**

**Fake mode** (default, no hardware needed):
```bash
export CUDA_VISIBLE_DEVICES=0  # Job sees virtual device
nvidia-smi  # Fails (no driver)
# Use for testing SLURM directives, not CUDA code
```

**Real mode** (requires hardware + nvidia-docker):
```bash
export CUDA_VISIBLE_DEVICES=0  # Real GPU
nvidia-smi  # Shows GPU memory, utilization
# Can run actual CUDA kernels
```

**Expected output (fake mode):**
```
========================================
GPU Job - Example 3
========================================

GPU Allocation:
  CUDA_VISIBLE_DEVICES: 0
  SLURM_GPUS: 1
  Requested GRES: gpu:1

Checking for GPU hardware...
• NVIDIA tools not available (fake GPU mode)
  This is normal if running without real GPU hardware.
  SLURM still allocates GPU resources and sets CUDA_VISIBLE_DEVICES.
```

**Expected output (real mode, if NVIDIA GPU available):**
```
GPU Allocation:
  CUDA_VISIBLE_DEVICES: 0
  SLURM_GPUS: 1

✓ NVIDIA tools found (real GPU mode)

GPU Information:
0, NVIDIA A100-40GB, 40960 MiB

GPU Utilization:
0, 10%, 2%
```

**Run it:**
```bash
docker exec slurmctld sbatch examples/03-gpu-job.sh
docker exec slurmctld cat slurm-*.out
```

---

### 4️⃣ Job Array

**File**: `04-job-array.sh`  
**Complexity**: ⭐⭐ Intermediate  
**Run time**: 5-10 seconds (but runs 10 tasks)

**What it does:**
- Creates 10 array instances
- Limits concurrency to 2 tasks (`%2`)
- Uses `SLURM_ARRAY_TASK_ID` to vary computation per instance
- Writes separate output file per task

**Key directives:**
```bash
#SBATCH --array=1-10%2         # 10 tasks, max 2 concurrent
#SBATCH --output=array-%a.out  # %a expands to array ID
```

**What you'll learn:**
- Job arrays for parameter sweeps
- Concurrent task limits (`%N`)
- `SLURM_ARRAY_TASK_ID` environment variable
- Separate output files per instance

**How it works:**

```
sbatch --array=1-10%2 job.sh
     ↓
Creates 10 job instances:
  job_id.1, job_id.2, ..., job_id.10
     ↓
SLURM scheduler runs at most 2 concurrently:
  T=0s:    Tasks 1, 2 start
  T=5s:    Tasks 1, 2 finish → Tasks 3, 4 start
  T=10s:   Tasks 3, 4 finish → Tasks 5, 6 start
  ... (continues until all 10 complete)
```

**Expected output:**

```
# File: array-1.out
========================================
Job Array Task - Example 4
========================================

Array Task Information:
  Job Array ID: 5
  Task ID (index): 1
  Job ID: 5.1
  Hostname: c1

Processing with parameter: 0.10
Task 1 computation:
  - Input parameter: 0.10
  - Computation complete
  - Result: 0.20

# File: array-2.out
...similar for task 2, 3, ... 10
```

**Monitor array jobs:**
```bash
# Submit array job
docker exec slurmctld sbatch examples/04-job-array.sh

# View all instances
docker exec slurmctld squeue
# Shows: 10.1, 10.2, 10.3, 10.4, 10.5, 10.6, 10.7, 10.8, 10.9, 10.10

# View only running tasks (max 2)
docker exec slurmctld squeue --states=RUNNING

# View completion status
docker exec slurmctld sacct --array
```

**Run it:**
```bash
docker exec slurmctld sbatch examples/04-job-array.sh
docker exec slurmctld squeue  # Monitor
docker exec slurmctld cat array-*.out  # View all outputs
```

---

### 5️⃣ Multi-Node MPI Job

**File**: `05-multi-node-mpi.sh`  
**Complexity**: ⭐⭐⭐ Advanced  
**Run time**: 10-15 seconds

**What it does:**
- Allocates 2 compute nodes
- Runs 2 tasks per node (4 total)
- Uses `srun` to execute across nodes
- Shows task-to-node mapping
- Tests inter-node connectivity

**Key directives:**
```bash
#SBATCH --nodes=2              # 2 compute nodes
#SBATCH --ntasks-per-node=2    # 2 tasks per node = 4 total
#SBATCH --ntasks=4             # Total task count
#SBATCH --cpus-per-task=1
```

**What you'll learn:**
- Multi-node job allocation
- Task distribution via `srun`
- MPI concepts (ranks, processes per node)
- Inter-node communication
- Using `SLURM_PROCID` for rank identification

**Job Layout:**

```
Physical Machines:
┌──────────────────┐    ┌──────────────────┐
│      Node c1     │    │      Node c2     │
├──────────────────┤    ├──────────────────┤
│ Task 0 (Rank 0)  │    │ Task 2 (Rank 2)  │
│ Task 1 (Rank 1)  │    │ Task 3 (Rank 3)  │
└──────────────────┘    └──────────────────┘
```

**Expected output:**

```
========================================
Multi-Node MPI Job - Example 5
========================================

Job Allocation Information:
  Total Nodes: 2
  Total Tasks: 4
  Tasks per Node: 2
  Assigned Nodes: c1,c2

Rank Distribution (simulated MPI):
================================
  MPI Rank 0 on c1 (CPU 1)
  MPI Rank 1 on c1 (CPU 1)
  MPI Rank 2 on c2 (CPU 1)
  MPI Rank 3 on c2 (CPU 1)

Inter-node communication test:
==============================
Node connectivity:
  ✓ c1 is reachable
  ✓ c2 is reachable

Multi-node MPI job simulation complete.
```

**Key srun parameters:**

```bash
srun -n $SLURM_NTASKS command
# -n: Number of tasks to spawn
# (Other options: -N nodes, -c cpus, --ntasks-per-node)
```

**Run it:**
```bash
docker exec slurmctld sbatch examples/05-multi-node-mpi.sh
docker exec slurmctld cat slurm-*.out
```

---

## Common Modifications

### Change Resource Request

```bash
# Increase CPU cores (Example 2)
#SBATCH --cpus-per-task=8  # was 4

# Increase memory
#SBATCH --mem=4G  # was 1G

# Extend time limit
#SBATCH --time=01:00:00  # was 00:10:00
```

### Chain Jobs (Sequential Execution)

```bash
# Submit job 1
JOB1=$(sbatch examples/01-simple-cpu-job.sh | awk '{print $NF}')

# Submit job 2 after job 1 completes successfully
sbatch --dependency=afterok:$JOB1 examples/02-multicore-job.sh

# View dependencies
docker exec slurmctld squeue --format="%i %j %a"
```

### Exclusive Node Access

```bash
#SBATCH --exclusive  # Job gets entire node(s), no sharing
# (Add to any example)
```

---

## Troubleshooting Examples

### Job not running?

```bash
# Check job status
docker exec slurmctld squeue
# Shows state: PD (pending), R (running), CA (cancelled)

# If PENDING, check why
docker exec slurmctld scontrol show job <job-id> | grep Reason
# May show: "Resources", "InvalidPartition", etc.

# Wait and retry
sleep 30
docker exec slurmctld squeue
```

### Output file missing?

```bash
# Job may still be running
docker exec slurmctld squeue

# Wait for completion and check
sleep 10
docker exec slurmctld cat slurm-*.out

# If still missing, check node health
docker exec slurmctld sinfo  # Nodes should show "idle", not "down"
```

### Script has syntax error?

```bash
# Test script locally
bash examples/01-simple-cpu-job.sh
# Shows any bash syntax errors

# Or test with sbatch (without submission)
docker exec slurmctld sbatch --test-only examples/01-simple-cpu-job.sh
```

---

## Next Steps

1. **Run all examples**: `sbatch examples/*.sh`
2. **Modify examples**: Change resource requests, run times, parameters
3. **Write your own**: Use as templates for your job scripts
4. **Explore advanced**: Read [docs/05-EXAMPLES.md](../docs/05-EXAMPLES.md) for details

---

## References

- [SLURM Sbatch Manual](https://slurm.schedmd.com/sbatch.html) — Official directives
- [docs/08-SLURM-BASICS.md](../docs/08-SLURM-BASICS.md) — SLURM fundamentals
- [docs/04-CONFIGURATION.md](../docs/04-CONFIGURATION.md) — Cluster tuning

---

**Happy cluster computing!** 🚀
