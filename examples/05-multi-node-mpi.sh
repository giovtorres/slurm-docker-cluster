#!/bin/bash
#
# SLURM Job Example 5: Multi-Node MPI Job
# Demonstrates distributed computing across multiple compute nodes
# Distributes tasks across nodes using srun
#
# Run: docker exec slurmctld sbatch examples/05-multi-node-mpi.sh
#

#SBATCH --job-name=mpi-job
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=2
#SBATCH --ntasks=4
#SBATCH --cpus-per-task=1
#SBATCH --mem-per-cpu=512M
#SBATCH --time=00:10:00
#SBATCH --output=mpi-job.out

echo "========================================"
echo "Multi-Node MPI Job - Example 5"
echo "========================================"
echo ""

echo "Job Allocation Information:"
echo "  Total Nodes: $SLURM_NNODES"
echo "  Total Tasks: $SLURM_NTASKS"
echo "  Tasks per Node: $SLURM_TASKS_PER_NODE"
echo "  Assigned Nodes: $SLURM_JOB_NODELIST"
echo ""

echo "Rank Distribution (simulated MPI):"
echo "================================="

# Use srun to execute on all allocated nodes
# This shows how tasks are distributed across compute nodes
srun -n $SLURM_NTASKS bash -c '
  RANK=$SLURM_PROCID
  HOSTNAME=$(hostname)
  echo "  MPI Rank $RANK on $HOSTNAME (CPU $SLURM_CPUS_PER_TASK)"
'

echo ""
echo "Inter-node communication test:"
echo "=============================="

# Show connectivity between nodes
echo "Node connectivity:"
for NODE in $(echo $SLURM_JOB_NODELIST | tr ',' '\n'); do
  if ping -c 1 -W 1 $NODE &> /dev/null; then
    echo "  ✓ $NODE is reachable"
  else
    echo "  ✗ $NODE is not reachable"
  fi
done

echo ""
echo "Multi-node MPI job simulation complete."
echo "In production, this would run your MPI-parallelized application."
