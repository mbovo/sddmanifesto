# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# build: render the site. The output is plain static files, identical for every
# target architecture, so this stage always runs natively on the build host
# ($BUILDPLATFORM) — multi-arch builds need no QEMU emulation.
# The Hugo version is pinned here only; the justfile reads it from this line.
# ---------------------------------------------------------------------------
FROM --platform=$BUILDPLATFORM ghcr.io/gohugoio/hugo:v0.173.0 AS build

# Absolute site origin (e.g. https://example.org/). Empty keeps hugo.toml's "/".
ARG BASE_URL=""
# Shown in the page footer.
ARG VERSION=dev

USER root
WORKDIR /src
COPY . .
RUN HUGO_PARAMS_VERSION="$VERSION" \
    hugo --gc --minify --panicOnWarning --destination /out ${BASE_URL:+--baseURL "$BASE_URL"}

# ---------------------------------------------------------------------------
# site: just the rendered files, for `docker build --target site --output ...`
# (used by `just site` and to attach a tarball to GitHub releases).
# ---------------------------------------------------------------------------
FROM scratch AS site
COPY --from=build /out /

# ---------------------------------------------------------------------------
# runtime: unprivileged nginx (uid 101) on port 8080, plain HTTP.
# TLS is terminated by the reverse proxy in front of it.
# No RUN instructions here, on purpose: keeps cross-arch builds emulation-free.
# ---------------------------------------------------------------------------
FROM nginxinc/nginx-unprivileged:1.31-alpine3.24

ARG VERSION=dev
ARG REVISION=unknown
LABEL org.opencontainers.image.title="sddmanifesto" \
      org.opencontainers.image.description="FAQ the system" \
      org.opencontainers.image.version="$VERSION" \
      org.opencontainers.image.revision="$REVISION"

COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /out /usr/share/nginx/html

USER 101
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
