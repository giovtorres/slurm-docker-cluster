# SLURM Docker Cluster - Quick Start

Get a fully functional SLURM cluster running in 5 minutes with fake GPU support.

## Prerequisites

- Docker Desktop or Docker Engine
- Docker Compose v2.0+
- 4GB RAM available
- No GPU hardware required (fake GPU mode)

## Quick Start (5 minutes)

### 1. Clone or Download This Repository

```bash
cd /tmp
git clone https://github.com/giovtorres/slurm-docker-cluster.git slurm-emulation
cd slurm-emulation
```

### 2. Start the Cluster

```bash
# Default: 2 CPU workers, no GPU
make up

# With fake GPU support (recommended for testing)
# Already enabled in .env by default
make up

# Wait 30 seconds for all services to start
sleep 30

# Verify cluster is ready
make status
```

You should see output like:
```
CONTAINER ID   IMAGE                    STATUS       PORTS
...
mysql          mariadb:12               Up 25s
slurmdbd       slurm-docker-cluster...  Up 20s
slurmctld      slurm-docker-cluster...  Up 15s
slurmrestd     slurm-docker-cluster...  Up 10s
cpu-worker     slurm-docker-cluster...  Up 8s
cpu-worker     slurm-docker-cluster...  Up 7s
gpu-worker     slurm-docker-cluster...  Up 2s (if GPU enabled)
```

### 3. Run a Quick Test Job

```bash
# Option 1: Use Makefile
make quick-test

# Option 2: Run comprehensive test suite
make test-integration

# Option 3: Run quick test manually
docker exec slurmctld sbatch --wrap="hostname && date" && sleep 5 && docker exec slurmctld squeue && docker exec slurmctld cat slurm-*.out 2>/dev/null | tail -3
```

### 4. Submit Your First Job

```bash
# Simple job
docker exec slurmctld sbatch --wrap="echo Hello from SLURM"

# Multi-node job (uses 2 nodes)
docker exec slurmctld sbatch -N 2 --wrap="srun hostname"

# Job array (5 parallel tasks)
docker exec slurmctld sbatch --array=1-5 --wrap="echo Task \$SLURM_ARRAY_TASK_ID"

# GPU job (fake GPU mode)
docker exec slurmctld sbatch --gres=gpu:1 --wrap="echo GPU job"

# Interactive shell on cluster
docker exec -it slurmctld bash
```

### 5. Check Cluster Status

```bash
# View nodes
docker exec slurmctld sinfo

# View running jobs
docker exec slurmctld squeue

# View node details
docker exec slurmctld sinfo -N -l

# View GPU configuration (if enabled)
docker exec slurmctld sinfo -o "%N %G"

# View job accounting
docker exec slurmctld sacct
```

### 6. Stop or Clean Up

```bash
# Stop cluster (keep data/volumes)
make down

# Remove everything (including volumes)
make clean

# Full rebuild
make rebuild
```

## Common Commands

```bash
# View help
make help

# View logs
make logs              # All logs
make logs-slurmctld    # Controller logs
make logs-slurmdbd     # Database logs
make logs-workers      # Worker node logs

# Interactive shell
make shell

# Scale workers
make scale-cpu-workers N=4    # Add 2 more CPU workers
make scale-gpu-workers N=2    # Add more GPU workers

# Configuration
make inspect           # View current config
make gpu-info          # Show GPU settings
make version           # Show SLURM version
```

## Configuration

Edit `.env` to customize:

```bash
# .env
SLURM_VERSION=26.05.5           # SLURM version to build
CPU_WORKER_COUNT=2              # Number of CPU workers
GPU_ENABLE=fake                 # fake, true, or false
GPU_WORKER_COUNT=1              # Number of GPU workers

# Optional: Enable monitoring with Elasticsearch/Kibana
#ELASTICSEARCH_HOST=http://elasticsearch:9200

# Optional: Enable Open OnDemand web portal
#OOD_ENABLE=true
```

After changing `.env`, restart:
```bash
make rebuild
```

## Understanding the Cluster

### Services

| Service | Role | Port |
|---------|------|------|
| **mysql** | Database backend | 3306 (internal) |
| **slurmdbd** | Accounting daemon | 6819 (internal) |
| **slurmctld** | Cluster controller | 6817 (internal), SSH 3022 |
| **slurmrestd** | REST API | 6820 |
| **cpu-worker** (c1, c2, ...) | CPU compute nodes | 6818 (internal) |
| **gpu-worker** (g1, g2, ...) | GPU compute nodes | 6818 (internal) |

### File Locations

| Path | Purpose |
|------|---------|
| `/tmp/slurm-emulation/` | Project root |
| `config/` | SLURM configuration templates |
| `tests/` | Integration test suite |
| `Dockerfile` | Container image definition |
| `docker-compose.yml` | Service definitions |
| `.env` | Environment configuration |
| `Makefile` | Automation targets |

### Data Persistence

Data is stored in named Docker volumes and persists across restarts:

```bash
# View volumes
make list-volumes

# Docker volumes:
# - etc_slurm        : SLURM configuration
# - etc_munge        : MUNGE authentication keys
# - var_log_slurm    : SLURM logs
# - slurm_jobdir     : Job working directories (/data)
# - var_lib_mysql    : Database data
# - home_ood         : User home directories
```

## Testing

### Run All Tests

```bash
# Comprehensive 8-test suite (10 minutes)
make test-integration

# Quick 1-job test (1 minute)
make test-quick

# CPU-only tests
make test

# GPU-specific tests (requires GPU_ENABLE=fake or true)
make test-gpu
```

### Test Coverage

The integration test suite (`tests/test-integration.sh`) includes:

1. ✓ Cluster startup and node registration
2. ✓ Simple CPU job execution
3. ✓ Multi-node job execution
4. ✓ Job array distribution
5. ✓ GPU allocation (fake or real)
6. ✓ Job dependencies (chain of tasks)
7. ✓ Node drain and job rescheduling
8. ✓ Job accounting in SlurmDBD

## Fake GPU Mode

No GPU hardware required! Perfect for testing and CI/CD.

```bash
# Already enabled in default .env
# Fake GPUs created automatically via mknod

# Test GPU functionality
make test-integration

# View GPU configuration
make gpu-info

# Submit GPU job
docker exec slurmctld sbatch --gres=gpu:1 --wrap="echo GPU test"

# Scale GPU workers
make scale-gpu-workers N=2
```

For detailed GPU setup and troubleshooting, see [FAKE_GPU.md](FAKE_GPU.md)

## Troubleshooting

### Cluster won't start

```bash
# Check Docker Compose status
docker compose ps

# View logs
docker compose logs

# Check Docker resources
docker system df

# Clean up and retry
make clean
make up
```

### Nodes won't register

```bash
# Wait longer (can take 30+ seconds)
sleep 30 && docker exec slurmctld sinfo

# Check slurmctld logs
make logs-slurmctld

# Check slurmdbd is running
docker compose ps slurmdbd
```

### Jobs stuck in PENDING

```bash
# Check resource availability
docker exec slurmctld sinfo

# Check job reason
docker exec slurmctld squeue -j <job_id> -o "%j %T %R"

# Check node configuration
docker exec slurmctld scontrol show node c1

# Try smaller resource request
docker exec slurmctld sbatch --mem=256 --wrap="echo smaller job"
```

### "No such image" error

```bash
# Rebuild image
make build

# Or full rebuild
make rebuild
```

### Out of disk space

```bash
# Clean up Docker system
docker system prune -a --volumes

# Try again
make up
```

## Next Steps

After getting familiar with the basics:

1. **Explore SLURM features**: Job arrays, dependencies, MPI jobs
2. **Enable monitoring**: Set `ELASTICSEARCH_HOST=http://elasticsearch:9200` in `.env`
3. **Enable Open OnDemand**: Set `OOD_ENABLE=true` in `.env` for web portal
4. **Submit real workloads**: Use actual research/application code
5. **Test scaling**: `make scale-cpu-workers N=10` for large clusters
6. **Read the documentation**: 
   - [FAKE_GPU.md](FAKE_GPU.md) - GPU setup and testing
   - [README.md](README.md) - Full project documentation
   - [Makefile](Makefile) - All available commands

## Example: Complete Workflow

```bash
# 1. Start cluster with fake GPU
make up
sleep 30

# 2. Verify setup
make status

# 3. Submit different job types
docker exec slurmctld sbatch --wrap="hostname"           # CPU job
docker exec slurmctld sbatch -N 2 --wrap="srun hostname" # Multi-node
docker exec slurmctld sbatch --array=1-10 --wrap="echo array"  # Array
docker exec slurmctld sbatch --gres=gpu:1 --wrap="gpu job"     # GPU

# 4. Monitor jobs
docker exec slurmctld squeue
docker exec slurmctld sinfo

# 5. Run comprehensive tests
make test-integration

# 6. View results
docker exec slurmctld sacct

# 7. Clean up
make down
```

## Getting Help

- **Command reference**: `make help`
- **Logs**: `make logs-all`
- **Configuration**: `make inspect`
- **GitHub Issues**: https://github.com/giovtorres/slurm-docker-cluster/issues
- **SLURM Documentation**: https://slurm.schedmd.com/

## Performance Tips

For best performance:

1. **Allocate sufficient Docker resources**:
   - 4+ GB RAM
   - 2+ CPU cores
   - 10+ GB disk space

2. **Use appropriate CPU_WORKER_COUNT**:
   - `N=2-4` for local development
   - `N=16+` for performance testing

3. **For large jobs**, increase container resource limits in `docker-compose.yml`

4. **Use fake GPU mode** for non-GPU testing (faster startup)

## Support

This is a simplified quick start. For complete documentation and advanced configuration, see:

- **Main README**: [README.md](README.md)
- **GPU Guide**: [FAKE_GPU.md](FAKE_GPU.md)
- **Upstream Project**: https://github.com/giovtorres/slurm-docker-cluster
- **SLURM Home**: https://slurm.schedmd.com/

Enjoy your SLURM cluster! 🚀
