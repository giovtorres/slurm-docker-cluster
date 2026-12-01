# SLURM Docker Cluster - Fake GPU Mode

## Overview

This SLURM Docker cluster supports three GPU modes for testing and production:

| Mode | Use Case | Requirements | GPU_ENABLE |
|------|----------|--------------|-----------|
| **Fake GPU** | Testing, CI/CD, Development | None - no GPU hardware needed | `fake` |
| **Real GPU** | Production with NVIDIA GPUs | NVIDIA GPU + nvidia-container-toolkit | `true` |
| **Disabled** | CPU-only cluster | None | `false` |

## Fake GPU Mode (Recommended for Testing)

Fake GPU mode allows you to test SLURM's GPU allocation logic **without any GPU hardware**. It's perfect for:

- CI/CD pipelines
- Local development and testing
- Learning SLURM's GPU features
- Testing job submission with `--gres=gpu:N`

### How It Works

Fake GPU mode uses Linux **mknod** to create fake device files that simulate NVIDIA GPUs:

```bash
/dev/nvidia0  → Character device (c 195 0)
/dev/nvidia1  → Character device (c 195 1)
/dev/nvidia2  → Character device (c 195 2)
...
/dev/nvidia7  → Character device (c 195 7)
```

SLURM's GRES (Generic Resource) system is configured to recognize these fake devices, allowing job scheduling logic to work normally without real GPU hardware.

### Setup

1. **Enable fake GPU mode in `.env`:**

```bash
# .env
GPU_ENABLE=fake
GPU_WORKER_COUNT=1
TASK_PLUGIN=task/none
```

2. **Start the cluster:**

```bash
docker compose --profile gpu up -d
# or
make up
```

3. **Verify GPU nodes are available:**

```bash
docker exec slurmctld sinfo -N -o "%N %G"
# Output:
# NODELIST GRES
# c1       N/A
# g1       gpu:1
```

### Testing Fake GPUs

#### Test 1: Basic GPU Allocation

```bash
# Submit a job requesting 1 GPU
docker exec slurmctld sbatch --gres=gpu:1 --wrap="echo GPU_JOB"

# Check job allocation
docker exec slurmctld squeue
docker exec slurmctld squeue -j <job_id> -o "%N %b"  # Shows node and GPU allocation
```

#### Test 2: Multiple GPUs

```bash
# Request 2 GPUs (fake mode supports 1-8)
docker exec slurmctld sbatch --gres=gpu:2 --wrap="echo TWO_GPUS"

# Request all available GPUs on a node
docker exec slurmctld sbatch --gres=gpu:8 --wrap="echo ALL_GPUS"
```

#### Test 3: GPU in Environment Variables

Jobs can access GPU information via SLURM environment variables:

```bash
docker exec slurmctld bash -c "cat > test_gpu.sh << 'EOF'
#!/bin/bash
echo \"Node: \$(hostname)\"
echo \"Job ID: \$SLURM_JOB_ID\"
echo \"GPU Devices: \$CUDA_VISIBLE_DEVICES\"  # May be set by SLURM
echo \"Allocated GPUs: \$SLURM_JOB_GPUS\"     # GPU allocation info
EOF
chmod +x test_gpu.sh
sbatch --gres=gpu:1 test_gpu.sh"
```

#### Test 4: Scaling GPU Workers

```bash
# Start with 2 GPU workers
make scale-gpu-workers N=2

# Verify
docker exec slurmctld sinfo | grep "^g"
```

### Configuration Files

**gres-fake.conf** (`config/common/gres-fake.conf`):
```
Name=gpu File=/dev/nvidia[0-7] Type=tesla_v100
```

This tells SLURM:
- Look for GPU devices at `/dev/nvidia0` through `/dev/nvidia7`
- Name them "gpu" in the GRES system
- Fake type is "tesla_v100" (cosmetic, doesn't affect fake mode)

**gres.conf vs gres-fake.conf**:
- `gres.conf` - For real GPUs (uses nvidia-ml detection)
- `gres-fake.conf` - For fake GPUs (uses mknod devices)
- Auto-selected by Dockerfile based on `GPU_ENABLE` value

### Environment Variables

When a job requests GPU resources in fake mode, SLURM sets environment variables that your application can read:

| Variable | Example | Notes |
|----------|---------|-------|
| `SLURM_JOB_GPUS` | `0,1` | Allocated GPU indices |
| `CUDA_VISIBLE_DEVICES` | May not be set in fake mode | Fake devices aren't real CUDA devices |
| `SLURM_GPUS_ON_NODE` | `1` | Number of GPUs available on the node |

### Limitations of Fake GPU Mode

⚠️ Important limitations:

1. **No actual GPU computation** - Fake devices don't perform GPU operations
2. **No CUDA libraries** - You can't run real CUDA code (no libnvidia-ml, etc.)
3. **For scheduling testing only** - Use for testing job allocation, queuing, and scheduling logic
4. **Single fake device per GPU slot** - Each allocated GPU maps to one fake device

### Switching Between Modes

#### From Fake GPU to Real GPU

```bash
# 1. Update .env
sed -i 's/GPU_ENABLE=fake/GPU_ENABLE=true/' .env

# 2. Set CUDA image (requires nvidia-container-toolkit on host)
echo "BUILDER_BASE=nvidia/cuda:13.1.1-devel-rockylinux9" >> .env
echo "RUNTIME_BASE=nvidia/cuda:13.1.1-base-rockylinux9" >> .env

# 3. Rebuild and restart
make rebuild

# 4. Verify real GPU detection
docker exec g1 nvidia-smi  # Should show real GPU info
```

#### From Real GPU to Fake GPU

```bash
# 1. Update .env
sed -i 's/GPU_ENABLE=true/GPU_ENABLE=fake/' .env

# 2. Remove CUDA image settings (optional)
# (They're just ignored when GPU_ENABLE=fake)

# 3. Rebuild and restart
make rebuild

# 4. Verify fake devices exist
docker exec g1 ls -la /dev/nvidia*
```

### Docker Entrypoint Fake GPU Setup

The `docker-entrypoint.sh` script automatically creates fake devices when needed:

```bash
setup_fake_gpu() {
    # Create /dev/nvidia0 through /dev/nvidia7
    # Major device: 195 (NVIDIA char device)
    # Minor device: 0-7 (device numbers)
    
    for i in {0..7}; do
        mknod /dev/nvidia${i} c 195 ${i}
        chmod 666 /dev/nvidia${i}
    done
    
    # Also create nvidiactl and nvidia-uvm for compatibility
    mknod /dev/nvidiactl c 195 255
    mknod /dev/nvidia-uvm c 243 0
}
```

This runs automatically on GPU worker containers when `GPU_ENABLE=fake`.

### Troubleshooting

**Q: GPU nodes show "down" state**
```bash
# Check logs
docker logs g1 | tail -20

# Resume node
docker exec slurmctld scontrol update NodeName=g1 State=RESUME
```

**Q: GPU allocation fails with "Invalid gres specification"**
```bash
# Check GRES configuration
docker exec slurmctld cat /etc/slurm/gres.conf

# Should show:
# Name=gpu File=/dev/nvidia[0-7] Type=tesla_v100
```

**Q: Fake devices not created**
```bash
# Check if fake GPU mode is enabled
docker exec g1 cat /dev/nvidia0

# If not found, manually create:
docker exec g1 bash -c 'mknod /dev/nvidia0 c 195 0 && chmod 666 /dev/nvidia0'
```

**Q: How to verify fake GPU is working**
```bash
# 1. Check device files exist
docker exec g1 ls -la /dev/nvidia*

# 2. Check GRES config
docker exec slurmctld cat /etc/slurm/gres.conf | grep -v "^#"

# 3. Submit test job
docker exec slurmctld sbatch --gres=gpu:1 --wrap="echo test" && sleep 3 && squeue

# 4. Check job ran (should be COMPLETED)
docker exec slurmctld sacct -j <job_id>
```

### Full Fake GPU Test Example

```bash
# 1. Enable fake GPU
echo "GPU_ENABLE=fake" > .env
echo "GPU_WORKER_COUNT=1" >> .env
echo "SLURM_VERSION=26.05.5" >> .env

# 2. Start cluster with GPU profile
make up

# 3. Wait for nodes to register (30 seconds)
sleep 30

# 4. Verify GPU nodes
docker exec slurmctld sinfo

# 5. Submit GPU job
docker exec slurmctld sbatch --gres=gpu:1 --wrap="hostname && date"

# 6. Run comprehensive tests
make test-integration

# 7. Expected output: "✓ GPU allocation successful"
```

### Real-World Use Cases

**Use Fake GPU Mode For:**
- ✅ CI/CD pipelines (GitHub Actions, GitLab CI, Jenkins)
- ✅ Testing job submission scripts with `--gres=gpu`
- ✅ Learning SLURM's GPU features without hardware
- ✅ Validating job schedulers and resource managers
- ✅ Development and debugging of SLURM configurations
- ✅ Local testing before deploying to real GPU clusters

**Don't Use Fake GPU Mode For:**
- ❌ Running actual GPU workloads (CUDA, ML frameworks, etc.)
- ❌ Performance benchmarking GPU-accelerated code
- ❌ Production systems requiring GPU computation

### Related Documentation

- SLURM GRES Configuration: https://slurm.schedmd.com/gres.conf.html
- SLURM GPU Allocation: https://slurm.schedmd.com/gres.html
- Docker Entrypoint: `docker-entrypoint.sh` (function `setup_fake_gpu()`)
- Main Project README: `README.md`

## See Also

- **Real GPU Setup**: For production GPU clusters, see GPU setup in main `README.md`
- **Test Suite**: Run `make test-integration` to test all features including fake GPUs
- **Docker Compose**: `docker-compose.yml` service definitions for gpu-worker
