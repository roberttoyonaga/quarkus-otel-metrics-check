# quarkus-otel-metrics-check

A minimal Quarkus app that exports the OpenTelemetry JVM metrics to a local
OpenTelemetry Collector. The collector writes every export to a file, and a
script lists each `jvm.*` metric with its last value, so you can check which
metrics are present and whether their values are plausible.

```
Quarkus app ──OTLP http/protobuf :4318──▶ otelcol-contrib (podman) ──▶ out/metrics.jsonl ──▶ scripts/list-metrics.sh
```

## Layout

| Path | What |
|---|---|
| `src/main/java/org/acme/WorkResource.java` | `/work`: allocates, runs `System.gc()`, waits on a monitor, does an HTTP call to `/ping`. Gives the GC, allocation, lock and network metrics something to measure |
| `src/main/resources/application.properties` | OTLP endpoint/protocol, 5 s export interval, traces and logs off |
| `collector/otel-collector.yaml` | Collector config: OTLP receiver (gRPC 4317, HTTP 4318) → `debug` (console) + `file` (`/out/metrics.jsonl`) |
| `scripts/run-collector.sh` | Runs `docker.io/otel/opentelemetry-collector-contrib` with podman (host network), mounts the config and `out/` |
| `scripts/load.sh [N]` | Calls `/work` N times, once per second (default 20) |
| `scripts/list-metrics.sh [file] [prefix]` | Prints `metric  attributes  last value` for every metric starting with `prefix` (default `jvm.`) |

The Quarkus version is `999-SNAPSHOT` (`pom.xml`), so it uses whatever Quarkus is
installed in `~/.m2`. Released versions before quarkusio/quarkus#59218 don't have
`quarkus.otel.instrument.jvm-jfr-metrics`.

## Run

Terminal 1, the collector (foreground, Ctrl-C to stop):

```bash
./scripts/run-collector.sh
```

Wait for `Everything is ready. Begin running and processing data.`

Terminal 2, build and run the app, generate load, list the metrics:

```bash
: > out/metrics.jsonl                         # start from an empty file

# JVM mode
./mvnw package -DskipTests
java -jar target/quarkus-app/quarkus-run.jar &

# or native mode, default config (no JFR)
export GRAALVM_HOME=/path/to/mandrel-or-graalvm   # or add -Dquarkus.native.container-build=true
./mvnw package -DskipTests -Dnative
./target/quarkus-otel-metrics-check-1.0.0-SNAPSHOT-runner &

./scripts/load.sh 20
sleep 6                                       # let one more export go out
kill %1
./scripts/list-metrics.sh
```

### JFR based metrics (opt-in)

`quarkus.otel.instrument.jvm-jfr-metrics` is a build-time property in **both** JVM
and native mode. Pass it when packaging. Passing it to `java -jar` or to the
native executable at run time has no effect.

```bash
# JVM mode
./mvnw package -DskipTests -Dquarkus.otel.instrument.jvm-jfr-metrics=true

# Native mode (also adds --enable-monitoring=jfr to the native-image build)
./mvnw package -DskipTests -Dnative -Dquarkus.otel.instrument.jvm-jfr-metrics=true
```

Or uncomment it in `src/main/resources/application.properties` to apply it to
every build.

### `jvm.cpu.limit` in a container

```bash
podman run --rm --network host --cpus=2 -v "$PWD/target:/app:Z" \
  registry.access.redhat.com/ubi10/ubi-minimal /app/quarkus-otel-metrics-check-1.0.0-SNAPSHOT-runner
```

With Mandrel 25.0.5.1, `jvm.cpu.limit` is 0 if the executable was built on a
host (not in a container), also when it runs in a container. Build with
`-Dquarkus.native.container-build=true` to get the real value. Fixed by GR-77109
(GraalVM 25.2+, backported to `mandrel/25.0` after 25.0.5.1).

## Reading the output

- **Metric missing** from the list: it wasn't produced.
- **Value 0** where real data is expected (e.g. `jvm.class.count` in a default
  native build): the metric is exported but its source doesn't work in that mode.
- The script shows the **last** export. Gauges like `jvm.cpu.recent_utilization`
  can legitimately be 0 if the app was idle during the last interval. Keep the
  load running while you list, or look at `out/metrics.jsonl` directly.
- The memory metrics have one line per pool. In native mode the code cache pools
  are always 0.

## Notes

- The app sets `quarkus.otel.exporter.otlp.protocol=http/protobuf` explicitly.
  With the Quarkus version this was tested on, the exporter used HTTP by
  default, and sending that to the gRPC port 4317 fails with
  `InvalidLineSeparatorException`.
- The collector runs as `-u 0:0` (numeric, the image is distroless). Under
  rootless podman that maps to your own user, so it can write to `out/`.

## Verified

2026-12-23, Fedora x86_64, Quarkus `999-SNAPSHOT` (quarkusio/quarkus#59224 head
`e6e38d49c15`), otelcol-contrib 0.167.0:

- JVM mode (HotSpot 25.0.3, G1): all default JMX metrics present with real values.
- Native, Mandrel 25.0.5.1, default config, built on the host: `jvm.class.*` = 0,
  `jvm.gc.duration` and `jvm.memory.limit` not produced; the other default
  metrics present.
