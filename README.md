# 🐳 SLURM Emulation: Local Cluster Simulator

[![Build](https://img.shields.io/badge/build-passing-brightgreen)](https://github.com/slurm-emulation/slurm-emulation)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Docker](https://img.shields.io/badge/docker-compose-2496ED?logo=docker)](https://www.docker.com)
[![SLURM](https://img.shields.io/badge/SLURM-23.11-0082CF)](https://slurm.schedmd.com)

Production-ready Docker Compose setup for running a local SLURM cluster without dedicated HPC hardware.

## Why Use This?

- **Learn SLURM** without access to a real supercomputer
- **Test job workflows** before submitting to production clusters
- **Integrate with CI/CD** pipelines for automated testing
- **Develop and debug** SLURM scripts locally in minutes
- **No specialized hardware** required—runs on Docker

## What's Included

✅ **Multi-node clustering** (slurmctld + 2 compute nodes, easily scaled)  
✅ **GPU support** (fake GRES or real passthrough mode)  
✅ **Job accounting** (slurmdbd + MySQL for historical tracking)  
✅ **Dynamic scaling** (add/remove compute nodes without restart)  
✅ **REST API** (optional Slurm REST daemon for programmatic access)  
✅ **Shared storage** (docker volumes for job data persistence)  
✅ **Production-grade config** (realistic slurm.conf and security setup)  
✅ **Comprehensive docs** (9 guides, troubleshooting, examples)

## Quick Start

**Prerequisites**: Docker, Docker Compose, 4GB RAM, 10GB disk space

```bash
# 1. Clone the repository
git clone https://github.com/slurm-emulation/slurm-emulation.git
cd slurm-emulation

# 2. Start the cluster
docker-compose up -d

# 3. Verify nodes are ready (wait 30 seconds)
docker exec slurmctld sinfo

# 4. Submit a test job
docker exec slurmctld bash -c 'cd /data && sbatch --wrap="hostname"'

# 5. Check results
docker exec slurmctld cat /data/slurm-*.out

# Stop the cluster
docker-compose down
```

For detailed setup, jump to [QUICKSTART.md](docs/01-QUICKSTART.md).

## Documentation

| Guide | Topic | Audience |
|-------|-------|----------|
| [QUICKSTART](docs/01-QUICKSTART.md) | 5-minute setup | Everyone |
| [INSTALLATION](docs/02-INSTALLATION.md) | Advanced setup & customization | DevOps/SysAdmins |
| [ARCHITECTURE](docs/03-ARCHITECTURE.md) | How SLURM works in containers | Developers |
| [CONFIGURATION](docs/04-CONFIGURATION.md) | Tuning cluster behavior | Advanced users |
| [EXAMPLES](docs/05-EXAMPLES.md) | 5 canonical job types | Job writers |
| [TROUBLESHOOTING](docs/06-TROUBLESHOOTING.md) | 10+ common issues & fixes | Everyone |
| [MONITORING](docs/07-MONITORING.md) | Viewing status & logs | Cluster operators |
| [SLURM BASICS](docs/08-SLURM-BASICS.md) | SLURM fundamentals (optional) | SLURM newcomers |
| [DEVELOPER GUIDE](docs/09-DEVELOPER-GUIDE.md) | Contributing & extending | Contributors |

## 5 Canonical Job Examples

Ready-to-run scripts in `examples/`:

| Example | Use Case | Key Directive |
|---------|----------|---------------|
| [01-simple-cpu-job.sh](examples/01-simple-cpu-job.sh) | Single-threaded task | `--ntasks=1` |
| [02-multicore-job.sh](examples/02-multicore-job.sh) | Multi-threaded parallelism | `--cpus-per-task=4` |
| [03-gpu-job.sh](examples/03-gpu-job.sh) | GPU resource allocation | `--gres=gpu:1` |
| [04-job-array.sh](examples/04-job-array.sh) | Parameter sweep (10 parallel) | `--array=1-10%2` |
| [05-multi-node-mpi.sh](examples/05-multi-node-mpi.sh) | Distributed computing | `--nodes=2 --ntasks-per-node=2` |

Run any example:
```bash
docker exec slurmctld sbatch examples/01-simple-cpu-job.sh
docker exec slurmctld squeue
docker exec slurmctld cat slurm-*.out
```

See [examples/README.md](examples/README.md) for detailed explanation of each.

## Key Features at a Glance

### Multi-Node Jobs
Run jobs across multiple compute nodes with automatic task distribution:
```bash
#SBATCH --nodes=2 --ntasks-per-node=4
srun hostname  # Shows tasks on different nodes
```

### Fake vs. Real GPU Modes
- **Fake mode** (default): Allocate GPU in job script, no real hardware needed
- **Real mode**: Pass through NVIDIA GPUs (requires `--gpus all` in docker-compose)

### Job Accounting
Historical tracking with slurmdbd:
```bash
docker exec slurmctld sacct --format=JobID,JobName,State,CPUTime,ExitCode
```

### Dynamic Scaling
Add or remove compute nodes without cluster restart:
```bash
docker-compose up -d --scale slurmd=5  # Scales to 5 compute nodes
```

### Shared Job Directory
All job outputs persisted to `./data/` on host—survives container restarts.

## System Architecture

```
┌─────────────────────────────────────────┐
│         Docker Bridge Network           │
├─────────────────────────────────────────┤
│                                         │
│  ┌──────────────┐  ┌──────────────┐    │
│  │   slurmctld  │──│   slurmdbd   │    │
│  │  (scheduler) │  │ (accounting) │    │
│  └──────────────┘  └──────────────┘    │
│         │                 │             │
│         │          ┌──────▼─────┐      │
│         │          │   MySQL    │      │
│         │          └────────────┘      │
│         │                              │
│    ┌────▼─────────────────────┐       │
│    │   Compute Nodes (c1, c2) │       │
│    │   slurmd instances       │       │
│    └──────────────────────────┘       │
│                                        │
│    ┌──────────────────────────┐       │
│    │  Shared Volumes:         │       │
│    │  /etc/slurm, /var/log,   │       │
│    │  /data (job output)      │       │
│    └──────────────────────────┘       │
│                                        │
└─────────────────────────────────────────┘
```

See [ARCHITECTURE.md](docs/03-ARCHITECTURE.md) for detailed data flow.

## Directory Structure

```
slurm-emulation/
├── README.md                    # This file
├── CONTRIBUTING.md              # Contributor guide
├── CHANGELOG.md                 # Release history
├── docker-compose.yml           # Service definitions
├── Dockerfile                   # SLURM build
├── Makefile                     # Automation
├── slurm.conf                   # Cluster config
├── gres.conf                    # GPU allocation (fake/real)
├── entrypoint.sh                # Container startup
├── docs/
│   ├── 01-QUICKSTART.md
│   ├── 02-INSTALLATION.md
│   ├── 03-ARCHITECTURE.md
│   ├── 04-CONFIGURATION.md
│   ├── 05-EXAMPLES.md
│   ├── 06-TROUBLESHOOTING.md
│   ├── 07-MONITORING.md
│   ├── 08-SLURM-BASICS.md
│   ├── 09-DEVELOPER-GUIDE.md
│   └── images/
│       ├── architecture.txt
│       └── cluster-topology.txt
├── examples/
│   ├── README.md
│   ├── 01-simple-cpu-job.sh
│   ├── 02-multicore-job.sh
│   ├── 03-gpu-job.sh
│   ├── 04-job-array.sh
│   └── 05-multi-node-mpi.sh
└── tests/
    └── integration-tests.sh
```

## Common Tasks

| Task | Command |
|------|---------|
| View cluster status | `docker exec slurmctld sinfo` |
| View running jobs | `docker exec slurmctld squeue` |
| View job details | `docker exec slurmctld scontrol show job <jobid>` |
| View accounting history | `docker exec slurmctld sacct --long` |
| View controller logs | `docker-compose logs slurmctld` |
| Check node health | `docker exec slurmctld sinfo --long` |
| Cancel a job | `docker exec slurmctld scancel <jobid>` |
| Inspect container network | `docker network inspect slurm-emulation_default` |

## Troubleshooting Quick Links

- **Cluster won't start?** → [Troubleshooting: Startup Issues](docs/06-TROUBLESHOOTING.md#cluster-wont-start)
- **Job stuck PENDING?** → [Troubleshooting: Job Issues](docs/06-TROUBLESHOOTING.md#job-stuck-pending)
- **Nodes showing "unknown"?** → [Troubleshooting: Node Issues](docs/06-TROUBLESHOOTING.md#nodes-showing-unknown)
- **Can't find job output?** → [Monitoring: Viewing Logs](docs/07-MONITORING.md#viewing-logs)

For comprehensive troubleshooting, see [TROUBLESHOOTING.md](docs/06-TROUBLESHOOTING.md).

## Contributing

Found a bug? Want to add a feature? See [CONTRIBUTING.md](CONTRIBUTING.md).

**Types of contributions welcome:**
- 🐛 Bug reports with reproduction steps
- ✨ New examples or job patterns
- 📖 Documentation improvements
- 🧪 Test additions
- 🏗️ Infrastructure enhancements

## Development Setup

```bash
# Run tests
make test

# Build image locally
make build

# Start cluster with verbose logging
docker-compose up  # (don't use -d to see logs)

# Scale compute nodes
make scale-cpu-workers N=4

# Clean everything
make clean
```

See [DEVELOPER-GUIDE.md](docs/09-DEVELOPER-GUIDE.md) for details.

## Limitations & Known Issues

- **No actual GPU execution** (fake mode): GPU directives are honored, but no CUDA code runs
- **Single-machine simulation**: All containers on one host (no real inter-node network optimization)
- **Accounting DB optional**: Job accounting works but can be disabled for simpler setups
- **No high-availability**: slurmctld is a single point of failure (not for production HPC)

This tool is designed for **learning, testing, and development**—not production clusters.

## License

MIT — See [LICENSE](LICENSE)

## References

- [SLURM Official Documentation](https://slurm.schedmd.com)
- [SLURM Sbatch Manual](https://slurm.schedmd.com/sbatch.html)
- [SLURM Sinfo Manual](https://slurm.schedmd.com/sinfo.html)
- [Docker Compose Docs](https://docs.docker.com/compose/)

## Support

- 📖 **Read the docs** → [docs/](docs/)
- 🔍 **Search issues** → [GitHub Issues](https://github.com/slurm-emulation/slurm-emulation/issues)
- 💬 **Ask questions** → [GitHub Discussions](https://github.com/slurm-emulation/slurm-emulation/discussions)
- 🐛 **Report bugs** → [New Issue](https://github.com/slurm-emulation/slurm-emulation/issues/new)

---

**Last updated**: December 1, 2026 | **SLURM version**: 23.11 | **Docker Compose**: v2.0+
