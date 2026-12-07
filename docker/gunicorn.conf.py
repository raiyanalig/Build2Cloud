from prometheus_flask_exporter.multiprocess import (
    GunicornInternalPrometheusMetrics
)


def child_exit(server, worker):
    """Clean up Prometheus metrics when a Gunicorn worker exits."""

    GunicornInternalPrometheusMetrics.mark_process_dead_on_child_exit(
        worker.pid
    )