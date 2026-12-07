# Use lightweight Python 3.12 image
FROM python:3.12-slim

# Python environment settings
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PROMETHEUS_MULTIPROC_DIR=/tmp/prometheus-multiproc

# Set working directory
WORKDIR /app

# Create a non-root user
RUN groupadd --system app && \
    useradd --system --gid app --home-dir /app app

# Install Python dependencies
COPY app/requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Copy application files
COPY --chown=app:app app/ ./app/

# Copy Gunicorn and startup configurations
COPY --chown=app:app docker/gunicorn.conf.py ./gunicorn.conf.py
COPY --chown=app:app docker/entrypoint.sh ./entrypoint.sh

# Create writable Prometheus multiprocess directory
RUN mkdir -p "$PROMETHEUS_MULTIPROC_DIR" && \
    chown -R app:app "$PROMETHEUS_MULTIPROC_DIR"

# Run as non-root user
USER app

EXPOSE 5000

# Initialize metrics directory before starting Gunicorn
ENTRYPOINT ["sh", "/app/entrypoint.sh"]

# Start Flask application using Gunicorn
CMD ["gunicorn", "--config", "/app/gunicorn.conf.py", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-", "app.app:app"]
