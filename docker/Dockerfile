FROM dhi.io/python:3-alpine3.23-dev AS builder

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PATH="/app/venv/bin:$PATH"

WORKDIR /app

RUN python -m venv /app/venv
COPY ./app/requirements.txt .

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --no-cache-dir -r requirements.txt

# Final Hardened Runtime stage

FROM dhi.io/python:3-alpine3.23

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PATH="/app/venv/bin:$PATH"

WORKDIR /app

COPY --from=builder /app/venv /app/venv

COPY ./app/main.py ./app/auth.py ./app/database.py ./app/models.py ./

COPY ./app/routers/ ./routers/

EXPOSE 8000

CMD ["opentelemetry-instrument", "python3", "main.py"]