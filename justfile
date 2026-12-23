# Everything runs in Docker: no local Hugo install needed.
# Override any of these from the environment, e.g. `IMAGE=ghcr.io/me/sddmanifesto just push`.

set shell := ["bash", "-euo", "pipefail", "-c"]

image     := env("IMAGE", "sddmanifesto")
version   := env("VERSION", `git describe --tags --always --dirty 2>/dev/null || echo dev`)
revision  := `git rev-parse HEAD 2>/dev/null || echo unknown`
base_url  := env("BASE_URL", "")
platforms := env("PLATFORMS", "linux/amd64,linux/arm64")
port      := env("PORT", "8080")

# The Hugo image is pinned once, in the Dockerfile (Dependabot bumps it there).
hugo_image := `sed -nE 's#^FROM .*(ghcr\.io/gohugoio/hugo:[^ ]+).*#\1#p' Dockerfile | head -n1`

build_args := "--build-arg VERSION=" + version + " --build-arg REVISION=" + revision + " --build-arg BASE_URL=" + base_url

# List recipes
default:
    @just --list --unsorted

# Live-reloading dev server on http://localhost:1313 (includes drafts)
serve:
    docker run --rm -it -p 1313:1313 \
      --user "$(id -u):$(id -g)" -e HUGO_CACHEDIR=/tmp/hugo_cache \
      -v "$PWD":/project {{ hugo_image }} \
      server --bind 0.0.0.0 --buildDrafts --poll 700ms

# Render the production site into ./public
site:
    rm -rf public
    docker build --target site --output type=local,dest=public {{ build_args }} .

# Build the runtime image for the local platform
build:
    docker build {{ build_args }} -t {{ image }}:{{ version }} -t {{ image }}:latest .

# Build, then serve the image on http://localhost:$PORT (default 8080), read-only rootfs like prod
run: build
    docker run --rm -it -p {{ port }}:8080 --read-only --tmpfs /tmp {{ image }}:{{ version }}

# Smoke-test an image: pages, 404, health, headers, non-root, read-only rootfs
smoke tag=(image + ":" + version):
    #!/usr/bin/env bash
    set -euo pipefail
    cid=$(docker run -d --read-only --tmpfs /tmp -p 127.0.0.1::8080 {{ tag }})
    cleanup() { rc=$?; [ "$rc" -eq 0 ] || docker logs "$cid" >&2 || true; docker rm -f "$cid" >/dev/null; exit "$rc"; }
    trap cleanup EXIT
    url="http://$(docker port "$cid" 8080/tcp | head -n1)"
    for _ in $(seq 1 40); do curl -fs "$url/healthz" >/dev/null && break || sleep 0.25; done
    check() { printf '  %-40s' "$1"; shift; if "$@" >/dev/null; then echo ok; else echo FAIL; return 1; fi; }
    echo "smoke-testing {{ tag }} at $url"
    check "/healthz returns ok"         bash -c "curl -fsS '$url/healthz' | grep -qx ok"
    check "/ renders the manifesto"     bash -c "curl -fsS '$url/' | grep -q '<h1'"
    check "stylesheet is served"        bash -c "css=\$(curl -fsS '$url/' | grep -oE '/css/main[^\" >]+\.css' | head -n1); curl -fsS \"$url\$css\" | grep -q ':root'"
    check "unknown path is a 404 page"  bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' '$url/nope')\" = 404 ]"
    check "CSP header is set"           bash -c "curl -fsSI '$url/' | grep -qi '^content-security-policy:'"
    check "nginx version is hidden"     bash -c "! curl -fsSI '$url/' | grep -qiE '^server:.*[0-9]'"
    check "runs as non-root"            bash -c "[ \"\$(docker exec '$cid' id -u)\" != 0 ]"

# Build the image and smoke-test it
test: build smoke

# Build for $PLATFORMS and push to $IMAGE (CI does this on main and on tags)
[confirm("Push a multi-arch image to the registry?")]
push:
    @[[ "{{ image }}" == */* ]] || { echo "set IMAGE to a registry path, e.g. IMAGE=ghcr.io/you/sddmanifesto" >&2; exit 1; }
    docker buildx build --platform {{ platforms }} {{ build_args }} \
      -t {{ image }}:{{ version }} --push .

# Tag v<semver> on HEAD and push it: CI then publishes the image and the GitHub release
[confirm("Create and push the release tag?")]
release semver:
    @[[ "{{ semver }}" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || { echo "usage: just release 1.2.3" >&2; exit 1; }
    @git diff --quiet && git diff --cached --quiet || { echo "working tree is dirty" >&2; exit 1; }
    git tag -a "v{{ semver }}" -m "v{{ semver }}"
    git push origin "v{{ semver }}"

# Remove build output
clean:
    rm -rf public resources/_gen .hugo_build.lock
