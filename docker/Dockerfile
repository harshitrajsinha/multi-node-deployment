FROM dhi.io/python:3-alpine3.23-dev AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/app/venv/bin:$PATH" \
    OTEL_SERVICE_NAME=social-media-app \
    OTEL_EXPORTER_OTLP_ENDPOINT=http://10.0.4.200:4317 \
    OTEL_EXPORTER_OTLP_PROTOCOL=grpc \
    OTEL_TRACES_EXPORTER=otlp \
    OTEL_EXPORTER_OTLP_INSECURE=true

WORKDIR /app

RUN python -m venv /app/venv
COPY ./app/requirements.txt .

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install -r requirements.txt

# Final Hardened Runtime stage

FROM dhi.io/python:3-alpine3.23

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/app/venv/bin:$PATH" \
    OTEL_SERVICE_NAME=social-media-app \
    OTEL_EXPORTER_OTLP_ENDPOINT=http://10.0.4.200:4317 \
    OTEL_EXPORTER_OTLP_PROTOCOL=grpc \
    OTEL_TRACES_EXPORTER=otlp \
    OTEL_EXPORTER_OTLP_INSECURE=true

WORKDIR /app

COPY --from=builder /app/venv /app/venv

COPY ./app/main.py ./app/auth.py ./app/database.py ./app/models.py ./

COPY ./app/routers/ ./routers/

EXPOSE 8000

CMD ["opentelemetry-instrument", "python3", "main.py"]