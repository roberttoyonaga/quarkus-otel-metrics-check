#!/usr/bin/env bash
# Starts the OpenTelemetry Collector (contrib image, for the file exporter) in the foreground.
# Listens on localhost:4317 (OTLP gRPC) and writes received metrics to out/metrics.jsonl.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${COLLECTOR_IMAGE:-docker.io/otel/opentelemetry-collector-contrib:latest}"

mkdir -p out
# -u 0:0 (numeric: the image is distroless): under rootless podman this maps to your own user, so the container can write to out/
exec podman run --rm --name otelcol --network host -u 0:0 \
  -v "$PWD/collector/otel-collector.yaml:/etc/otelcol-contrib/config.yaml:Z" \
  -v "$PWD/out:/out:Z" \
  "$IMAGE"
