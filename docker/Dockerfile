# Build Python dependencies separately so compiler packages
# are not included in the production image.
FROM python:3.12.16-alpine3.25 AS builder

WORKDIR /build

RUN apk add --no-cache build-base

COPY app/requirements.txt ./requirements.txt

RUN pip wheel --no-cache-dir --wheel-dir /wheels -r requirements.txt


# Minimal production runtime
FROM python:3.12.16-alpine3.25

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PROMETHEUS_MULTIPROC_DIR=/tmp/prometheus-multiproc

WORKDIR /app

# Update Alpine packages and create a non-root application user.
RUN apk --no-cache upgrade \
    && addgroup -S app \
    && adduser -S -G app -h /app app

COPY app/requirements.txt ./requirements.txt
COPY --from=builder /wheels /wheels

RUN pip install --no-cache-dir --no-index \
        --find-links=/wheels \
        -r requirements.txt \
    && rm -rf /wheels /root/.cache/pip

COPY --chown=app:app app/ ./app/
COPY --chown=app:app docker/gunicorn.conf.py ./gunicorn.conf.py
COPY --chown=app:app docker/entrypoint.sh ./entrypoint.sh

RUN mkdir -p "$PROMETHEUS_MULTIPROC_DIR" \
    && chown -R app:app "$PROMETHEUS_MULTIPROC_DIR"

USER app

EXPOSE 5000

ENTRYPOINT ["sh", "/app/entrypoint.sh"]

CMD ["gunicorn", "--config", "/app/gunicorn.conf.py", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-", "app.app:app"]
