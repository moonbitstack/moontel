name = "moonbitstack/moontel"

version = "0.3.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moontel"

license = "Apache-2.0"

keywords = [
  "opentelemetry",
  "otel",
  "otlp",
  "otlp-json",
  "otlp-http",
  "otlp-protobuf",
  "otlp-grpc",
  "protobuf",
  "grpc",
  "tracing",
  "distributed-tracing",
  "trace-context",
  "w3c-trace-context",
  "traceparent",
  "tracestate",
  "baggage",
  "span",
  "sampler",
  "propagation",
  "metrics",
  "meter",
  "counter",
  "updowncounter",
  "gauge",
  "histogram",
  "summary",
  "metric-sdk",
  "cardinality",
  "exemplar",
  "logs",
  "logging",
  "log-record",
  "semconv",
  "semantic-conventions",
  "genai",
  "exporter",
  "batching",
  "retry",
  "backoff",
  "prometheus",
  "observability",
  "telemetry",
  "instrumentation",
  "asgi",
  "moonbit",
]

description = "OpenTelemetry for MoonBit."

source = "src"

import {
  "moonbitstack/moonast@0.3.3",
  "moonbitlang/parser@0.4.9",
  "moonbitlang/async@0.22.11",
  "moonbitstack/moonasgi@0.12.0",
  "moonbitstack/moonasgi-mid@0.1.0",
  "moonbitstack/moonbase@0.5.2",
  "moonbitstack/moonseed@0.2.2",
  "moonbitstack/moonfetch@0.2.2",
  "moonbitstack/moonlog@0.3.0",
  "moonbitstack/moonzip@0.5.0",
  "moonbitstack/moonp8s@0.2.2",
  "moonbitstack/moonjson@0.5.2",
  "moonbitstack/moonrpc@0.22.5",
  "moonbitstack/moonhttp@0.16.2",
  "moonbitstack/moonproto@0.2.2",
}
