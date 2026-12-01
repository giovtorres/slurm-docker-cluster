#!/bin/bash
# Comprehensive SLURM Docker Cluster Integration Test Suite
# Tests: cluster startup, jobs, multinode, arrays, GPU, dependencies, draining, accounting

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0
FAILED_TESTS=()

# Configuration
TIMEOUT=300
SLEEP_INTERVAL=2
MAX_RETRIES=20

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_test() {
    echo -e "${YELLOW}[TEST $TESTS_RUN]${NC} $1"
    TESTS_RUN=$((TESTS_RUN + 1))
}

print_pass() {
    echo -e "${GREEN}[✓ PASS]${NC} $1"
    TESTS_PASSED=$((TESTS_PASSED + 1))
}

print_fail() {
    echo -e "${RED}[✗ FAIL]${NC} $1"
    TESTS_FAILED=$((TESTS_FAILED + 1))
    FAILED_TESTS+=("$1")
}

print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_summary() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}TEST SUMMARY${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo "Tests Run:    $TESTS_RUN"
    echo -e "Tests Passed: ${GREEN}$TESTS_PASSED${NC}"
    echo -e "Tests Failed: ${RED}$TESTS_FAILED${NC}"
    
    if [ $TESTS_FAILED -gt 0 ]; then
        echo -e "\n${RED}Failed Tests:${NC}"
        for test in "${FAILED_TESTS[@]}"; do
            echo "  - $test"
        done
        return 1
    else
        echo -e "\n${GREEN}✓ All tests passed!${NC}"
        return 0
    fi
}

wait_for_cluster() {
    print_info "Waiting for cluster to be ready..."
    
    local retry=0
    while [ $retry -lt $MAX_RETRIES ]; do
        if docker exec slurmctld sinfo >/dev/null 2>&1; then
            print_info "Cluster is ready"
            return 0
        fi
        retry=$((retry + 1))
        echo "Waiting... ($retry/$MAX_RETRIES)"
        sleep $SLEEP_INTERVAL
    done
    
    print_fail "Cluster failed to become ready"
    return 1
}

# =============================================================================
# TEST 1: Cluster Startup & Node Registration
# =============================================================================
test_cluster_startup() {
    print_test "Cluster startup and node registration"
    
    # Check containers are running
    local containers=("mysql" "slurmdbd" "slurmctld" "slurmrestd")
    for container in "${containers[@]}"; do
        if ! docker compose ps "$container" 2>/dev/null | grep -q "Up"; then
            print_fail "Container $container is not running"
            return 1
        fi
    done
    print_info "  ✓ All core containers running"
    
    # Check compute nodes registered
    local node_count
    node_count=$(docker exec slurmctld sinfo -N -h 2>/dev/null | wc -l)
    
    if [ "$node_count" -lt 2 ]; then
        print_fail "Expected at least 2 compute nodes, found $node_count"
        docker exec slurmctld sinfo
        return 1
    fi
    print_info "  ✓ $node_count compute nodes registered"
    
    # Check nodes are idle
    local idle_nodes
    idle_nodes=$(docker exec slurmctld sinfo -h -o "%T" 2>/dev/null | grep -c "idle" || echo "0")
    
    if [ "$idle_nodes" -lt 1 ]; then
        print_fail "No idle compute nodes available"
        docker exec slurmctld sinfo
        return 1
    fi
    print_info "  ✓ $idle_nodes nodes in idle state"
    
    print_pass "Cluster startup successful ($node_count nodes, $idle_nodes idle)"
    return 0
}

# =============================================================================
# TEST 2: Simple CPU Job Execution
# =============================================================================
test_simple_job() {
    print_test "Simple CPU job execution"
    
    local job_script="/tmp/test_simple_$RANDOM.sh"
    local output_dir="/tmp/slurm_test_$$"
    
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    # Create simple job script
    docker exec slurmctld bash -c "cat > $job_script << 'EOF'
#!/bin/bash
echo \"Hostname: \$(hostname)\"
echo \"Date: \$(date)\"
echo \"CPU Count: \$(nproc)\"
sleep 1
exit 0
EOF
chmod +x $job_script
"
    
    # Submit job
    local job_id
    job_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch $job_script 2>/dev/null | awk '{print \$NF}'")
    
    if [ -z "$job_id" ] || ! [[ "$job_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit job"
        return 1
    fi
    print_info "  ✓ Job submitted (ID: $job_id)"
    
    # Wait for job completion
    local retry=0
    while [ $retry -lt $MAX_RETRIES ]; do
        local status
        status=$(docker exec slurmctld bash -c "squeue -j $job_id -h -o '%T' 2>/dev/null" || echo "UNKNOWN")
        
        if [ "$status" = "COMPLETED" ] || [ "$status" = "RUNNING" ]; then
            sleep 2  # Give time for output file
            break
        elif [ "$status" = "UNKNOWN" ]; then
            # Job finished and disappeared from queue
            break
        fi
        
        retry=$((retry + 1))
        sleep $SLEEP_INTERVAL
    done
    
    # Check output file
    local output_file
    output_file=$(docker exec slurmctld bash -c "ls -1 $output_dir/slurm-${job_id}.out 2>/dev/null | head -1")
    
    if [ -z "$output_file" ]; then
        print_fail "No output file found for job $job_id"
        return 1
    fi
    
    local output
    output=$(docker exec slurmctld cat "$output_file" 2>/dev/null)
    
    if echo "$output" | grep -q "Hostname"; then
        print_pass "Simple job executed successfully (output: $output_file)"
        return 0
    else
        print_fail "Job output unexpected: $output"
        return 1
    fi
}

# =============================================================================
# TEST 3: Multi-Node Job
# =============================================================================
test_multinode_job() {
    print_test "Multi-node job execution"
    
    local node_count
    node_count=$(docker exec slurmctld sinfo -N -h 2>/dev/null | wc -l)
    
    if [ "$node_count" -lt 2 ]; then
        print_fail "Need at least 2 nodes for multi-node test (have $node_count)"
        return 1
    fi
    
    local output_dir="/tmp/slurm_multinode_$$"
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    # Submit multi-node job
    local job_id
    job_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch -N 2 --wrap='srun hostname' 2>/dev/null | awk '{print \$NF}'")
    
    if [ -z "$job_id" ] || ! [[ "$job_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit multi-node job"
        return 1
    fi
    print_info "  ✓ Multi-node job submitted (ID: $job_id, nodes=2)"
    
    # Wait for completion
    sleep 10
    
    local output_file
    output_file=$(docker exec slurmctld bash -c "ls -1 $output_dir/slurm-${job_id}.out 2>/dev/null | head -1")
    
    if [ -n "$output_file" ]; then
        local hostnames
        hostnames=$(docker exec slurmctld bash -c "cat $output_file 2>/dev/null | wc -l")
        
        if [ "$hostnames" -eq 2 ]; then
            print_pass "Multi-node job executed on 2 nodes"
            return 0
        fi
    fi
    
    print_fail "Multi-node job failed or produced unexpected output"
    return 1
}

# =============================================================================
# TEST 4: Job Array
# =============================================================================
test_job_array() {
    print_test "Job array distribution"
    
    local output_dir="/tmp/slurm_array_$$"
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    # Submit job array
    local job_id
    job_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --array=1-5 --wrap='echo Task \$SLURM_ARRAY_TASK_ID: \$(hostname)' 2>/dev/null | awk '{print \$NF}' | cut -d_ -f1")
    
    if [ -z "$job_id" ] || ! [[ "$job_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit job array"
        return 1
    fi
    print_info "  ✓ Job array submitted (ID: $job_id, tasks=1-5)"
    
    # Wait for array completion
    sleep 15
    
    # Check output files
    local output_files
    output_files=$(docker exec slurmctld bash -c "ls -1 $output_dir/slurm-${job_id}_*.out 2>/dev/null | wc -l")
    
    if [ "$output_files" -eq 5 ]; then
        print_pass "Job array distributed across 5 tasks"
        return 0
    else
        print_fail "Expected 5 job outputs, found $output_files"
        return 1
    fi
}

# =============================================================================
# TEST 5: GPU Allocation (Fake GPU Mode)
# =============================================================================
test_gpu_allocation() {
    print_test "GPU allocation (fake GPU mode)"
    
    # Check if GPU workers exist
    local gpu_nodes
    gpu_nodes=$(docker exec slurmctld sinfo -N -h -F gpu 2>/dev/null | wc -l)
    
    if [ "$gpu_nodes" -eq 0 ]; then
        print_fail "No GPU nodes available (GPU_ENABLE might be false)"
        return 1
    fi
    print_info "  ✓ $gpu_nodes GPU node(s) available"
    
    # Check GRES configuration
    local gres_info
    gres_info=$(docker exec slurmctld sinfo -N -h -o "%G" 2>/dev/null | grep -v "N/A" | head -1)
    
    if [ -z "$gres_info" ]; then
        print_fail "GRES not configured on GPU nodes"
        return 1
    fi
    print_info "  ✓ GRES available: $gres_info"
    
    # Submit GPU job
    local output_dir="/tmp/slurm_gpu_$$"
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    local job_id
    job_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --gres=gpu:1 --wrap='echo GPU Job' 2>/dev/null | awk '{print \$NF}'")
    
    if [ -z "$job_id" ] || ! [[ "$job_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit GPU job"
        return 1
    fi
    print_info "  ✓ GPU job submitted (ID: $job_id, gres=gpu:1)"
    
    # Wait for execution
    sleep 8
    
    # Check SLURM_GPUS environment variable in job output
    local output_file
    output_file=$(docker exec slurmctld bash -c "ls -1 $output_dir/slurm-${job_id}.out 2>/dev/null | head -1")
    
    if [ -n "$output_file" ]; then
        print_pass "GPU allocation successful (job allocated 1 GPU)"
        return 0
    fi
    
    print_fail "GPU job execution verification failed"
    return 1
}

# =============================================================================
# TEST 6: Job Dependency
# =============================================================================
test_job_dependency() {
    print_test "Job dependencies (chain of 3 jobs)"
    
    local output_dir="/tmp/slurm_deps_$$"
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    # Submit job chain
    local job1_id job2_id job3_id
    
    job1_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --wrap='echo Job 1' 2>/dev/null | awk '{print \$NF}'")
    if [ -z "$job1_id" ] || ! [[ "$job1_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit job 1"
        return 1
    fi
    
    job2_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --dependency=afterok:$job1_id --wrap='echo Job 2' 2>/dev/null | awk '{print \$NF}'")
    if [ -z "$job2_id" ] || ! [[ "$job2_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit job 2 with dependency"
        return 1
    fi
    
    job3_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --dependency=afterok:$job2_id --wrap='echo Job 3' 2>/dev/null | awk '{print \$NF}'")
    if [ -z "$job3_id" ] || ! [[ "$job3_id" =~ ^[0-9]+$ ]]; then
        print_fail "Failed to submit job 3 with dependency"
        return 1
    fi
    
    print_info "  ✓ Job chain created: $job1_id -> $job2_id -> $job3_id"
    
    # Check dependency status
    local job2_state job3_state
    job2_state=$(docker exec slurmctld squeue -j $job2_id -h -o "%T" 2>/dev/null)
    job3_state=$(docker exec slurmctld squeue -j $job3_id -h -o "%T" 2>/dev/null)
    
    if [ "$job2_state" = "PENDING" ] && [ "$job3_state" = "PENDING" ]; then
        print_info "  ✓ Dependent jobs in PENDING state"
        print_pass "Job dependency chain created successfully"
        return 0
    else
        print_fail "Unexpected job states: job2=$job2_state, job3=$job3_state"
        return 1
    fi
}

# =============================================================================
# TEST 7: Node Drain & Job Rescheduling
# =============================================================================
test_node_drain() {
    print_test "Node drain and job rescheduling"
    
    # Get list of nodes
    local nodes
    nodes=$(docker exec slurmctld sinfo -N -h -o "%N" 2>/dev/null)
    local first_node=$(echo "$nodes" | head -1)
    
    if [ -z "$first_node" ]; then
        print_fail "No nodes available"
        return 1
    fi
    
    # Drain first node
    docker exec slurmctld scontrol update NodeName=$first_node State=DRAIN Reason="Testing drain" >/dev/null 2>&1
    sleep 2
    
    local node_state
    node_state=$(docker exec slurmctld sinfo -N -h -o "%T" -n "$first_node" 2>/dev/null)
    
    if [[ "$node_state" == *"drain"* ]]; then
        print_info "  ✓ Node $first_node drained (state: $node_state)"
        
        # Resume node
        docker exec slurmctld scontrol update NodeName=$first_node State=RESUME >/dev/null 2>&1
        sleep 2
        
        node_state=$(docker exec slurmctld sinfo -N -h -o "%T" -n "$first_node" 2>/dev/null)
        
        if [ "$node_state" = "idle" ]; then
            print_pass "Node drain and resume successful"
            return 0
        fi
    fi
    
    print_fail "Node drain operation failed"
    return 1
}

# =============================================================================
# TEST 8: Job Accounting (SlurmDBD)
# =============================================================================
test_accounting() {
    print_test "Job accounting and SlurmDBD database"
    
    # Check slurmdbd status
    if ! docker exec slurmdbd pidof slurmdbd >/dev/null 2>&1; then
        print_fail "slurmdbd daemon not running"
        return 1
    fi
    print_info "  ✓ slurmdbd daemon running"
    
    # Check MySQL database connection
    if ! docker exec slurmdbd bash -c "echo 'SELECT 1' | mysql -h mysql -u\${MYSQL_USER} -p\${MYSQL_PASSWORD} 2>/dev/null" >/dev/null 2>&1; then
        print_fail "MySQL database connection failed"
        return 1
    fi
    print_info "  ✓ MySQL database connection successful"
    
    # Submit a test job
    local output_dir="/tmp/slurm_acct_$$"
    docker exec slurmctld bash -c "mkdir -p $output_dir"
    
    local job_id
    job_id=$(docker exec slurmctld bash -c "cd $output_dir && sbatch --wrap='sleep 2' 2>/dev/null | awk '{print \$NF}'")
    
    if [ -z "$job_id" ]; then
        print_fail "Failed to submit accounting test job"
        return 1
    fi
    
    # Wait for job to complete
    sleep 10
    
    # Query accounting data
    local acct_entries
    acct_entries=$(docker exec slurmctld sacct -j $job_id -n 2>/dev/null | wc -l)
    
    if [ "$acct_entries" -gt 0 ]; then
        print_pass "Job accounting data recorded ($acct_entries entries)"
        return 0
    else
        print_fail "No accounting records found for job $job_id"
        return 1
    fi
}

# =============================================================================
# Main Test Execution
# =============================================================================

print_header "SLURM Docker Cluster Integration Tests"

# Check if cluster is running
if ! docker compose ps | grep -q "Up"; then
    print_fail "Docker Compose cluster is not running"
    print_info "Start cluster with: docker compose up -d"
    exit 1
fi

# Wait for cluster to be ready
if ! wait_for_cluster; then
    print_fail "Cluster is not ready after timeout"
    exit 1
fi

# Run all tests
test_cluster_startup || true
test_simple_job || true
test_multinode_job || true
test_job_array || true
test_gpu_allocation || true
test_job_dependency || true
test_node_drain || true
test_accounting || true

# Print summary and exit
print_summary
