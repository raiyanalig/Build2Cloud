"""Configure Prometheus metrics for pytest."""

import os
import tempfile

# Create a temporary directory for Prometheus test metrics
_metrics_directory = tempfile.TemporaryDirectory(
    prefix="easydeploy-pytest-prometheus-"
)

# Set the required environment variable before importing the Flask app
os.environ["PROMETHEUS_MULTIPROC_DIR"] = _metrics_directory.name