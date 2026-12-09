#!/bin/bash

if [[ -n $SLURM_JOB_LICENSES ]]; then
    if [[ "$SLURM_JOB_LICENSES" == "qss"* ]]; then
	echo "export VAST_QOS_POLICY=$SLURM_JOB_ID"
    fi
fi
