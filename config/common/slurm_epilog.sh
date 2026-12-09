#!/bin/bash


if [[ -n $SLURM_JOB_LICENSES ]]; then
    if [[ "$SLURM_JOB_LICENSES" == "qss"* ]]; then
	if [[ -d /tmp/sys/module/sunrpc/parameters/ ]]; then
            echo "" > /tmp/sys/module/sunrpc/parameters/job_id_var_names
	fi
    fi
fi

