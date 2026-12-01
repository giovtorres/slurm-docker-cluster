#!/bin/bash
# Quick SLURM cluster test - single simple job

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}=== SLURM Quick Test ===${NC}\n"

# Check cluster status
echo -e "${YELLOW}Cluster Status:${NC}"
docker exec slurmctld sinfo || {
    echo -e "${RED}✗ Cluster not ready${NC}"
    exit 1
}

echo ""
echo -e "${YELLOW}Submitting test job...${NC}"

OUTPUT_DIR="/tmp/slurm_quicktest_$$"
docker exec slurmctld bash -c "mkdir -p $OUTPUT_DIR"

JOB_ID=$(docker exec slurmctld bash -c "cd $OUTPUT_DIR && sbatch --wrap='hostname && date && sleep 2' 2>/dev/null | awk '{print \$NF}'")

if [ -z "$JOB_ID" ]; then
    echo -e "${RED}✗ Failed to submit job${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Job submitted (ID: $JOB_ID)${NC}"

echo -e "${YELLOW}Waiting for completion...${NC}"
sleep 10

OUTFILE=$(docker exec slurmctld ls -1 $OUTPUT_DIR/slurm-${JOB_ID}.out 2>/dev/null | head -1)

if [ -n "$OUTFILE" ]; then
    echo ""
    echo -e "${YELLOW}Job Output:${NC}"
    docker exec slurmctld cat "$OUTFILE"
    echo -e "\n${GREEN}✓ Test successful!${NC}"
else
    echo -e "${RED}✗ No job output found${NC}"
    exit 1
fi
