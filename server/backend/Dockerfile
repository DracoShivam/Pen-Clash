# Backend image. Build context: server/backend. Run ./run.sh catalog first so that
# catalog.json matches the game data. NOT built or tested yet (nothing may be deployed).
FROM python:3.14-slim

# Refuses to start until real secrets, Postgres and a fleet allocator are configured.
ENV PENFIGHT_ENV=production
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /srv

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app
COPY catalog.json .

RUN useradd --system --uid 10001 --home-dir /srv penfight \
    && mkdir .run && chown penfight .run
USER penfight

EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s CMD ["python", "-c", \
    "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]

# One worker per container; scale by adding containers. Behind a load balancer add
# --forwarded-allow-ips=<its address> so rate limits see real client addresses.
CMD ["uvicorn", "--factory", "app.main:create_app", "--host", "0.0.0.0", "--port", "8000", \
     "--no-access-log", "--timeout-graceful-shutdown", "20"]
