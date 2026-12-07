
# Use lightweight Python 3.12 image
FROM python:3.12-slim

# Python environment settings
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

# Set working directory inside container
WORKDIR /app

# Create a non-root user
RUN groupadd --system app && \
    useradd --system --gid app --home-dir /app app

# Copy dependency file
COPY app/requirements.txt ./requirements.txt

# Install application dependencies
RUN pip install --no-cache-dir -r requirements.txt

# Copy Flask application
COPY --chown=app:app app/ ./app/

# Run container as non-root user
USER app

# Application port
EXPOSE 5000

# Start Flask using Gunicorn
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-", "app.app:app"]
