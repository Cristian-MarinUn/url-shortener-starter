# Imagen del servicio: Python 3.11 (la versión del contrato), sin root.
FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PORT=8080

WORKDIR /app

# Primero las dependencias, para aprovechar la caché de capas.
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

# Usuario sin privilegios: si alguien compromete la app, no es root dentro del contenedor.
RUN useradd --no-create-home --uid 10001 appuser
USER appuser

EXPOSE 8080

# Cloud Run inyecta $PORT; exec para que uvicorn reciba las señales de apagado.
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT}"]
