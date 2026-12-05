#!/usr/bin/env bash

# Smoke-tests the vote image built by the workflow. The check is deliberately
# limited to proving that the container starts and serves HTTP 200 on /.
set -euo pipefail

# These values let the same script run unchanged on GitHub Actions or locally.
HOST_PORT="${HOST_PORT:-18080}"
IMAGE_NAME="${IMAGE_NAME:-vote-smoke:pr}"
CONTAINER_NAME="${CONTAINER_NAME:-vote-smoke-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}}"
READY_TIMEOUT_SECONDS="${READY_TIMEOUT_SECONDS:-60}"
REQUEST_TIMEOUT_SECONDS="${REQUEST_TIMEOUT_SECONDS:-2}"
RETRY_DELAY_SECONDS="${RETRY_DELAY_SECONDS:-2}"

response_file="$(mktemp)"

# Always remove the temporary container. Failed runs also emit its logs first
# so the CI output contains the application output needed for diagnosis.
# shellcheck disable=SC2329
cleanup() {
  local status=$?
  if [[ "$status" -ne 0 ]]; then
    echo "::group::Vote container logs"
    docker logs "$CONTAINER_NAME" 2>&1 || true
    echo "::endgroup::"
  fi
  docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  rm -f "$response_file"
  exit "$status"
}
trap cleanup EXIT

# Start the newly built image with only the smoke-test port published locally.
docker run -d \
  --name "$CONTAINER_NAME" \
  --publish "127.0.0.1:${HOST_PORT}:80" \
  "$IMAGE_NAME" >/dev/null

# Gunicorn needs a short startup period, so poll rather than requiring the
# first request to succeed immediately. The deadline keeps the check bounded.
deadline=$((SECONDS + READY_TIMEOUT_SECONDS))
while (( SECONDS < deadline )); do
  # A stopped container cannot become ready later; fail now and let the EXIT
  # trap print its logs.
  running="$(docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null || true)"
  if [[ "$running" != "true" ]]; then
    echo "Vote container exited before becoming ready."
    exit 1
  fi

  # curl writes only the numeric status here. A connection failure produces
  # HTTP 000, which is retried like any other non-200 response.
  http_code="$(curl --silent --show-error \
    --output "$response_file" \
    --write-out '%{http_code}' \
    --max-time "$REQUEST_TIMEOUT_SECONDS" \
    "http://127.0.0.1:${HOST_PORT}/" || true)"

  # The smoke test passes only for an exact HTTP 200 response.
  if [[ "$http_code" == "200" ]]; then
    echo "Vote smoke test passed: GET / returned HTTP 200."
    exit 0
  fi

  echo "GET / returned HTTP ${http_code:-000}; retrying."
  sleep "$RETRY_DELAY_SECONDS"
done

echo "Vote smoke test timed out after ${READY_TIMEOUT_SECONDS} seconds."
exit 1
