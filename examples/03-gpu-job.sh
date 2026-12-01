#!/bin/bash
#
# SLURM Job Example 3: GPU Job
# Demonstrates GPU resource allocation and device visibility
# Works in both fake and real GPU modes
#
# Run: docker exec slurmctld sbatch examples/03-gpu-job.sh
#

#SBATCH --job-name=gpu-job
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --gres=gpu:1
#SBATCH --mem=2G
#SBATCH --time=00:05:00
#SBATCH --output=gpu-job.out

echo "========================================"
echo "GPU Job - Example 3"
echo "========================================"
echo ""

echo "GPU Allocation:"
echo "  CUDA_VISIBLE_DEVICES: $CUDA_VISIBLE_DEVICES"
echo "  SLURM_GPUS: $SLURM_GPUS"
echo "  Requested GRES: gpu:1"
echo ""

echo "Checking for GPU hardware..."
if command -v nvidia-smi &> /dev/null; then
  echo "✓ NVIDIA tools found (real GPU mode)"
  echo ""
  echo "GPU Information:"
  nvidia-smi --query-gpu=index,name,memory.total --format=csv,noheader
  echo ""
  echo "GPU Utilization:"
  nvidia-smi --query-gpu=index,utilization.gpu,utilization.memory --format=csv,noheader
else
  echo "• NVIDIA tools not available (fake GPU mode)"
  echo "  This is normal if running without real GPU hardware."
  echo "  SLURM still allocates GPU resources and sets CUDA_VISIBLE_DEVICES."
  echo ""
  echo "To enable real GPUs:"
  echo "  1. Have NVIDIA GPU installed"
  echo "  2. Enable nvidia-docker in docker-compose.yml"
  echo "  3. Set runtime: nvidia in services.slurmd"
fi

echo ""
echo "GPU job allocation test complete."
