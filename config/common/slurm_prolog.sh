#!/bin/bash


if [[ -n $SLURM_JOB_LICENSES ]]; then
    if [[ "$SLURM_JOB_LICENSES" == "qss"* ]]; then
	mkdir -p /tmp/sys/module/sunrpc/parameters/
        echo VAST_QOS_POLICY > /tmp/sys/module/sunrpc/parameters/job_id_var_names
    fi
fi

