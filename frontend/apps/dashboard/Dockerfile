# OSCA dashboard for Railway (build context = repository root, see /railway.json).
# Stage 1 builds the Flutter web app; stage 2 serves it with Caddy and forwards
# /api to the backend on the Oracle server (API_UPSTREAM), so the browser sees one
# address and the login cookies stay first-party.
ARG FLUTTER_VERSION=3.47.5

FROM debian:bookworm-slim AS build
ARG FLUTTER_VERSION
RUN apt-get update && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
 && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}"
RUN flutter config --no-analytics --enable-web && flutter precache --web

WORKDIR /app/frontend
COPY frontend/ ./
WORKDIR /app/frontend/apps/dashboard
RUN flutter pub get && flutter build web --release --dart-define=API_BASE_URL=same-origin

FROM caddy:2-alpine
COPY frontend/apps/dashboard/railway.Caddyfile /etc/caddy/Caddyfile
COPY --from=build /app/frontend/apps/dashboard/build/web /srv
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
