#!/bin/bash
#
# SLURM Job Example 4: Job Array
# Demonstrates parameter sweep with multiple parallel instances
# Submits 10 array tasks with 2 running concurrently
#
# Run: docker exec slurmctld sbatch examples/04-job-array.sh
# Note: This creates an array job. Use squeue to see all instances.
#

#SBATCH --job-name=array-sweep
#SBATCH --array=1-10%2
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:05:00
#SBATCH --output=array-%a.out

echo "========================================"
echo "Job Array Task - Example 4"
echo "========================================"
echo ""

# Get array task ID
TASK_ID=$SLURM_ARRAY_TASK_ID

echo "Array Task Information:"
echo "  Job Array ID: $SLURM_ARRAY_JOB_ID"
echo "  Task ID (index): $TASK_ID"
echo "  Job ID: $SLURM_JOB_ID"
echo "  Hostname: $(hostname)"
echo ""

# Parameter sweep: use task ID as input parameter
# This example simulates processing with different parameters
PARAMETER=$(echo "scale=2; $TASK_ID * 0.1" | bc)

echo "Processing with parameter: $PARAMETER"
echo "Task $TASK_ID computation:"

# Simulate different work for each task
sleep $((TASK_ID % 3 + 1))  # Sleep 1-3 seconds based on task ID

echo "  - Input parameter: $PARAMETER"
echo "  - Computation complete"
echo "  - Result: $(echo "$PARAMETER * 2" | bc)"

echo ""
echo "Array task $TASK_ID completed."
echo ""
echo "Note: When you submit this job, SLURM creates 10 instances."
echo "With --array=1-10%2, only 2 run concurrently."
echo "Use 'squeue' to monitor all instances:"
echo "  docker exec slurmctld squeue"
