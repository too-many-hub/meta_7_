# Telegram bot (aiogram, long polling).
# Railway / Fly.io / Docker: root papkadan build qilinadi.
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

COPY bot/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY bot/ ./

CMD ["python", "main.py"]
