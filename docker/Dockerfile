# Build stage with shell & package manager available

FROM python:alpine3.24 AS builder

WORKDIR /app

COPY ./app/requirements.txt .

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --prefix=/install -r requirements.txt

# Final Hardened Runtime stage

FROM dhi.io/python:3-alpine3.23

WORKDIR /app

COPY --from=builder /install /usr/local

COPY ./app/main.py ./app/auth.py ./app/database.py ./app/models.py ./

COPY ./app/routers/ ./routers/

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:8000/health || exit 1

CMD ["opentelemetry-instrument", "python3", "main.py"]