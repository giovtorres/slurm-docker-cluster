#!/bin/bash
#
# SLURM Job Example 1: Simple CPU Job
# Runs a single-threaded task (hostname, system info, Python hello)
#
# Run: docker exec slurmctld sbatch examples/01-simple-cpu-job.sh
#

#SBATCH --job-name=simple-cpu
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:05:00
#SBATCH --output=simple-cpu.out

echo "========================================"
echo "Simple CPU Job - Example 1"
echo "========================================"
echo ""

echo "Job Information:"
echo "  Job ID: $SLURM_JOB_ID"
echo "  Job Name: $SLURM_JOB_NAME"
echo "  Hostname: $(hostname)"
echo "  CPUs Available: $SLURM_CPUS_PER_TASK"
echo ""

echo "System Information:"
uname -a
echo ""

echo "Running Python hello world:"
python3 << 'PYTHON_EOF'
import socket
print(f"Python hello from {socket.gethostname()}")
print(f"Job ID: {os.environ.get('SLURM_JOB_ID', 'N/A')}")
import os
PYTHON_EOF

echo ""
echo "Job completed successfully."
