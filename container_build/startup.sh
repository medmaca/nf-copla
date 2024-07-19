#!/bin/bash
# Activate the conda environment
source /opt/conda/etc/profile.d/conda.sh
conda activate copla

# Change to the project root directory
# cd /usr/copla

# Run the command passed to the container
exec "$@"