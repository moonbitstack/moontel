// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "TelConfig parses OTEL env vars and merges overlays" {
  let env : Map[String, String] = {
    "OTEL_SERVICE_NAME": "billing",
    "OTEL_RESOURCE_ATTRIBUTES": "deployment.environment.name=prod,region=us-east",
    "OTEL_TRACES_SAMPLER": "TRACEIDRATIO",
    "OTEL_TRACES_SAMPLER_ARG": "0.25",
    "OTEL_PROPAGATORS": "tracecontext, b3",
    "OTEL_EXPORTER_OTLP_ENDPOINT": "http://otel:4318",
    "OTEL_EXPORTER_OTLP_COMPRESSION": "zstd",
    "OTEL_BSP_MAX_QUEUE_SIZE": "4096",
  }
  let cfg = TelConfig::from_env(env)
  assert_eq(cfg.service_name, "billing")
  assert_eq(cfg.sampler, "traceidratio")
  assert_eq(cfg.sampler_arg, "0.25")
  assert_eq(cfg.propagators, ["tracecontext", "b3"])
  assert_eq(cfg.otlp_endpoint, "http://otel:4318")
  assert_eq(cfg.otlp_compression, "zstd")
  assert_eq(cfg.bsp_max_queue_size, 4096)
  let merged = cfg.merge({ ..default_config, service_name: "orders", })
  assert_eq(merged.service_name, "orders")
  assert_eq(merged.otlp_endpoint, "http://otel:4318")
}
