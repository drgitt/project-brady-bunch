# syntax=docker/dockerfile:1.7
# Agent OS web app: builds the Flutter web app, then serves it with nginx.
#
#   docker build -t agentos-web app
#   docker run -p 8080:8080 -e SUPABASE_URL=... -e SUPABASE_ANON_KEY=... agentos-web
#
# Without SUPABASE_URL / SUPABASE_ANON_KEY the app runs on demo data.

ARG FLUTTER_VERSION=3.50.1

# ---- build ------------------------------------------------------------------
# buildpack-deps already has curl, git, unzip and xz, so the build needs no apt.
FROM --platform=$BUILDPLATFORM buildpack-deps:bookworm AS build
ARG FLUTTER_VERSION
# Optional: bake the backend into the build instead of setting it at run time.
ARG SUPABASE_URL=""
ARG SUPABASE_ANON_KEY=""
# Served from a sub-path? e.g. --build-arg BASE_HREF=/agentos/
ARG BASE_HREF=/

# Behind a TLS-inspecting proxy? Pass its CA: --secret id=extra_ca,src=proxy-ca.crt
RUN --mount=type=secret,id=extra_ca,required=false \
    if [ -s /run/secrets/extra_ca ]; then \
      cp /run/secrets/extra_ca /usr/local/share/ca-certificates/extra-ca.crt && update-ca-certificates; \
    fi

RUN useradd -m -u 1000 builder
USER builder
WORKDIR /home/builder

RUN curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
      | tar -xJ \
 && git config --global --add safe.directory /home/builder/flutter
ENV PATH="/home/builder/flutter/bin:/home/builder/flutter/bin/cache/dart-sdk/bin:${PATH}" \
    FLUTTER_SUPPRESS_ANALYTICS=true \
    CI=true
RUN flutter config --no-analytics --enable-web >/dev/null && flutter precache --web

WORKDIR /home/builder/app
# Dependencies first, so code changes reuse this layer.
COPY --chown=builder pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY --chown=builder . .
# --no-web-resources-cdn: serve CanvasKit from this image, not www.gstatic.com,
# so the app also works on a network without internet access.
RUN flutter build web --release --no-web-resources-cdn --base-href "${BASE_HREF}" \
      --dart-define=SUPABASE_URL="${SUPABASE_URL}" \
      --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}"

# ---- test: docker build --target test app ---------------------------------
FROM build AS test
RUN flutter analyze --no-fatal-infos && flutter test

# ---- serve ------------------------------------------------------------------
FROM nginxinc/nginx-unprivileged:1.29-alpine AS web
LABEL org.opencontainers.image.title="Agent OS web app" \
      org.opencontainers.image.description="Live view of all your AI agents" \
      org.opencontainers.image.source="https://github.com/drgitt/project-brady-bunch"

COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY docker/40-agentos-config.sh /docker-entrypoint.d/40-agentos-config.sh
COPY --from=build --chown=nginx:nginx /home/builder/app/build/web /usr/share/nginx/html

ENV SUPABASE_URL="" SUPABASE_ANON_KEY=""
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
