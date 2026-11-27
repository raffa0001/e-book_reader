#!/usr/bin/env bash
# Ephemeral APK build in Docker: fetch -> build -> copy out -> delete.
#
# Nothing is left on the host except dist/app-debug.apk (and the cached
# image, unless --clean). First run downloads the pinned toolchain
# (~1.5 GB); afterwards layer cache makes rebuilds much faster.
#
#   bash tools/docker_build.sh           # build, keep image for rebuilds
#   bash tools/docker_build.sh --clean   # also remove the image after
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="ebooks-build:3.50.1"
CLEAN=0
[ "${1:-}" = "--clean" ] && CLEAN=1

echo ">> docker build (pinned toolchain in docker/Dockerfile)"
docker build -f docker/Dockerfile -t "$IMAGE" .

mkdir -p dist
echo ">> flutter build apk --debug (inside container)"
docker run --rm -v "$PWD/dist:/out" "$IMAGE" \
  cp build/app/outputs/flutter-apk/app-debug.apk /out/app-debug.apk

echo ">> done: dist/app-debug.apk"
if [ "$CLEAN" = 1 ]; then
  echo ">> removing image (--clean)"
  docker rmi "$IMAGE"
fi
