#!/bin/bash
#
# SLURM Job Example 2: Multi-Core Job
# Demonstrates multi-threaded parallelism using OpenMP-style concurrency
#
# Run: docker exec slurmctld sbatch examples/02-multicore-job.sh
#

#SBATCH --job-name=multicore
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=1G
#SBATCH --time=00:10:00
#SBATCH --output=multicore.out

echo "========================================"
echo "Multi-Core Job - Example 2"
echo "========================================"
echo ""

# Set number of threads to match allocated CPUs
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK

echo "Job Configuration:"
echo "  Allocated CPUs: $SLURM_CPUS_PER_TASK"
echo "  OMP Threads: $OMP_NUM_THREADS"
echo "  Hostname: $(hostname)"
echo ""

echo "Starting parallel computation (simulated)..."
echo ""

# Simulate multi-threaded work by spawning background processes
echo "Spawning $OMP_NUM_THREADS parallel tasks..."
for i in $(seq 1 $OMP_NUM_THREADS); do
  (
    echo "  Task $i starting on $(hostname) (PID $$)"
    sleep 2  # Simulate work
    echo "  Task $i completed"
  ) &
done

# Wait for all background processes
wait

echo ""
echo "All parallel tasks completed."
echo "Job successfully used $SLURM_CPUS_PER_TASK CPU cores."
