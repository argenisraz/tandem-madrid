# ---- Stage 1: install dependencies ----
FROM python:3.12.8-slim-bookworm AS build
WORKDIR /app
# Dependencies first: this layer stays cached while only the code changes.
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- Stage 2: run ----
FROM python:3.12.8-slim-bookworm
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080
WORKDIR /app
COPY --from=build /install /usr/local
COPY app ./app
# Never run as root inside the container.
RUN useradd --uid 10001 --no-create-home appuser
USER appuser
EXPOSE 8080
CMD ["python", "-m", "app"]
