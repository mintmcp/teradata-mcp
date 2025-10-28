#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM_DIR="${SCRIPT_DIR}/upstream"

DOCKER_USER="mintmcp"
DOCKER_REPO="teradata"
VERSION="latest"

usage() {
  cat <<'EOF'
Usage: ./build-and-push.sh [options]

Options:
  --version, -v <value>   Version/tag to build (defaults to latest)
  --user, -u <value>      Docker Hub username/namespace (defaults to mintmcp)
  --repo, -r <value>      Docker Hub repository name (defaults to teradata)
  --help, -h              Show this message

Examples:
  ./build-and-push.sh --version latest
  ./build-and-push.sh --version 1.0.0 --user mydockeruser --repo teradata
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version|-v)
      shift
      if [[ $# -eq 0 ]]; then
        echo "Error: --version requires a value" >&2
        usage
        exit 1
      fi
      VERSION="$1"
      ;;
    --user|-u)
      shift
      if [[ $# -eq 0 ]]; then
        echo "Error: --user requires a value" >&2
        usage
        exit 1
      fi
      DOCKER_USER="$1"
      ;;
    --repo|-r)
      shift
      if [[ $# -eq 0 ]]; then
        echo "Error: --repo requires a value" >&2
        usage
        exit 1
      fi
      DOCKER_REPO="$1"
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown argument '$1'" >&2
      usage
      exit 1
      ;;
  esac
  shift
done

IMAGE_NAME="${DOCKER_USER}/${DOCKER_REPO}"

echo "Building ${IMAGE_NAME}:${VERSION}"

# Ensure submodule is present
git -C "${SCRIPT_DIR}" submodule update --init --recursive upstream

# Fetch latest refs from upstream
git -C "${UPSTREAM_DIR}" fetch origin --tags --prune

checkout_ref() {
  local ref="$1"
  if git -C "${UPSTREAM_DIR}" rev-parse --verify --quiet "${ref}^{commit}" >/dev/null; then
    git -C "${UPSTREAM_DIR}" checkout "${ref}"
    return 0
  fi
  if git -C "${UPSTREAM_DIR}" rev-parse --verify --quiet "v${ref}^{commit}" >/dev/null; then
    git -C "${UPSTREAM_DIR}" checkout "v${ref}"
    return 0
  fi
  echo "Error: unable to find ref '${ref}' (or 'v${ref}')" >&2
  exit 1
}

if [[ "${VERSION}" == "latest" ]]; then
  echo "Checking out upstream main branch..."
  git -C "${UPSTREAM_DIR}" checkout main
  git -C "${UPSTREAM_DIR}" pull --ff-only origin main
else
  echo "Checking out upstream ref '${VERSION}'..."
  checkout_ref "${VERSION}"
fi

# Build using upstream submodule as context
docker build --platform linux/amd64 \
  -f "${SCRIPT_DIR}/Dockerfile" \
  -t "${IMAGE_NAME}:${VERSION}" \
  "${UPSTREAM_DIR}"

# Push the version
docker push "${IMAGE_NAME}:${VERSION}"

# Get and display the image SHA
IMAGE_SHA=$(docker inspect --format='{{index .RepoDigests 0}}' "${IMAGE_NAME}:${VERSION}")
echo "Image SHA: ${IMAGE_SHA}"
