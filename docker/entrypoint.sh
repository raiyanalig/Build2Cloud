#!/bin/sh

set -eu

# Set the Prometheus multiprocess directory
export PROMETHEUS_MULTIPROC_DIR="${PROMETHEUS_MULTIPROC_DIR:-/tmp/prometheus-multiproc}"

# Create the directory if it does not exist
mkdir -p "$PROMETHEUS_MULTIPROC_DIR"

# Remove old metrics before starting Gunicorn
rm -f "$PROMETHEUS_MULTIPROC_DIR"/*.db

# Start the application
exec "$@"