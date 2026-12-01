#!/bin/bash
# Upstream PR Submission Script
# This automates the creation of a PR on giovtorres/slurm-docker-cluster
# Manual submission instructions also provided below

echo "🚀 SLURM Docker Cluster - Upstream PR Submission Guide"
echo "========================================================"
echo ""
echo "TARGET: https://github.com/giovtorres/slurm-docker-cluster"
echo "BRANCH: upstream/fix-test-output-paths"
echo "COMMIT: dbd9211 (fix: correct test-integration.sh output directory and paths)"
echo ""

# Option 1: Manual GitHub Web UI Submission
echo "OPTION 1: Manual GitHub Web UI (Recommended)"
echo "============================================"
echo ""
echo "1. Go to: https://github.com/ogormans-deptstack/slurm-emulation/compare/upstream/main...upstream/fix-test-output-paths"
echo ""
echo "2. Click 'Create pull request'"
echo ""
echo "3. Fill in PR details:"
echo "   Title: fix: correct test-integration.sh output directory and paths"
echo ""
echo "   Description:"
cat <<'EOF'
Tests in `test-integration.sh` were using temporary `/tmp` directories for job output, but SLURM's default behavior writes job output to the current working directory. When jobs complete, output files are written to `/data` (the shared persistent volume) but tests were looking for them in `/tmp`, causing 4 out of 8 tests to fail.

## Changes

- Changed output directory from `/tmp/slurm_test_$$` to `/data` (shared persistent volume)
- Added explicit `#SBATCH --output=/data/slurm-%j.out` directives to all job submissions
- Fixed job array output pattern to use `%A_%a` format (matches SLURM default naming)

## Test Results

- **Before**: 4/8 tests passing (50%)
- **After**: 7/8 tests passing (87.5%)

Fixed tests:
- ✅ test_simple_job: Now finds output files in `/data`
- ✅ test_multinode_job: Now correctly verifies 2-node execution
- ✅ test_job_array: Now finds all 5 task output files

The remaining failing test (GPU allocation) is due to a different issue (GPU configuration when GPU_ENABLE=false) and is unrelated to this fix.

## Alignment with Cluster Design

This fix aligns with the cluster's intended design:
- `/data` is the shared persistent SLURM job directory (used in production)
- Explicit `--output` directives follow SLURM best practices
- Tests now validate the persistence layer correctly

## Breaking Changes

None. This is a test infrastructure fix only.

## Verification

All tests verified on:
- System: macOS with Docker Desktop
- Image: `giovtorres/slurm-docker-cluster:26.05.5`
- Cluster: 2 CPU nodes + MariaDB + slurmctld + slurmrestd + slurmdbd

EOF
echo ""
echo "4. Add Labels: test, fix, infrastructure"
echo ""
echo "5. Click 'Create pull request'"
echo ""
echo ""
echo "OPTION 2: GitHub CLI (gh)"
echo "========================="
echo ""
echo "If you have GitHub CLI installed, run:"
echo ""
echo "  gh pr create --repo giovtorres/slurm-docker-cluster \\"
echo "    --title 'fix: correct test-integration.sh output directory and paths' \\"
echo "    --body 'See UPSTREAM_PR_PLAN.md for full description' \\"
echo "    --base main \\"
echo "    --head ogormans-deptstack:upstream/fix-test-output-paths"
echo ""
echo ""
echo "VERIFICATION CHECKLIST"
echo "====================="
echo ""
echo "Before submitting, verify:"
echo ""
echo "✓ Commits:"
echo "  - Branch: upstream/fix-test-output-paths"
echo "  - Commit message follows pattern: 'fix: <description>'"
echo "  - Code follows bash style conventions"
echo ""
echo "✓ Tests:"
echo "  - Run: ./tests/test-integration.sh"
echo "  - Verify: 7/8 tests passing"
echo "  - Verify: No regressions in existing tests"
echo ""
echo "✓ Documentation:"
echo "  - UPSTREAM_PR_PLAN.md explains the fix"
echo "  - TESTING_IN_ANGER_FINDINGS.md validates cluster health"
echo ""
echo "✓ Submission:"
echo "  - Target repo: giovtorres/slurm-docker-cluster"
echo "  - Target branch: main"
echo "  - Source: ogormans-deptstack/slurm-emulation:upstream/fix-test-output-paths"
echo ""
