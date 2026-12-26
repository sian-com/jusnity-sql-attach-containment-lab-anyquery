FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN groupadd -r appuser && useradd -r -g appuser -s /sbin/nologin appuser

WORKDIR /app
COPY server.py policy.py engine.py entrances.json ./

USER appuser
EXPOSE 8000
CMD ["python", "server.py"]
