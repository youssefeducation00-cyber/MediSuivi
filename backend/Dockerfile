FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 DJANGO_SETTINGS_MODULE=config.production
WORKDIR /app
COPY requirements-lock.txt requirements-production.txt ./
RUN pip install --no-cache-dir -r requirements-production.txt \
    && groupadd --gid 10001 medisuivi \
    && useradd --uid 10001 --gid medisuivi --no-create-home medisuivi
COPY . .
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 && rm -rf /var/lib/apt/lists/*
RUN python tools/install_message_models.py
RUN mkdir -p /app/private_media /app/staticfiles /app/.local/backups \
    && chown -R medisuivi:medisuivi /app/private_media /app/staticfiles /app/.local
USER medisuivi
EXPOSE 8000
# Only the private proxy network reaches this port. The proxy overwrites XFF.
CMD ["uvicorn", "config.asgi:application", "--host", "0.0.0.0", "--port", "8000", "--workers", "2", "--proxy-headers", "--forwarded-allow-ips", "*", "--no-access-log"]
