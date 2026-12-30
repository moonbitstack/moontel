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

///|
test "TelConfig::resolve applies Preset < Config < Flat precedence" {
  let env_cfg = TelConfig::from_env({
    "OTEL_SERVICE_NAME": "billing",
    "OTEL_EXPORTER_OTLP_ENDPOINT": "http://otel:4318",
    "OTEL_EXPORTER_OTLP_COMPRESSION": "gzip",
  })
  // Preset < Config < Flat with default Wins::Extra
  let resolved = TelConfig::resolve(
    base=env_cfg,
    service_name="checkout",
    bsp_max_queue_size=1024,
  )
  assert_eq(resolved.service_name, "checkout")
  assert_eq(resolved.otlp_endpoint, "http://otel:4318")
  assert_eq(resolved.otlp_compression, "gzip")
  assert_eq(resolved.bsp_max_queue_size, 1024)
  assert_eq(resolved.bsp_max_export_batch_size, 512)
  // Wins::Base keeps base values on conflict
  let kept = TelConfig::resolve(
    base=env_cfg,
    service_name="checkout",
    wins=@moonknob.Wins::Base,
  )
  assert_eq(kept.service_name, "billing")
  // OnClash::Warn records the conflicting key
  let warned : Array[String] = []
  let _ = TelConfig::resolve(
    base=env_cfg,
    service_name="checkout",
    clash=@moonknob.OnClash::Warn(fn(msg) { warned.push(msg) }),
  )
  assert_eq(warned.length(), 1)
  assert_true(warned[0].contains("service_name"))
}

///|
test "TelConfig implements moonknob Mergeable" {
  let m = @moonknob.Merge::new(@moonknob.Wins::Extra)
  let base = {
    ..default_config,
    service_name: "alpha",
    bsp_max_queue_size: 512,
  }
  let over = { ..default_config, service_name: "beta", otlp_protocol: "grpc", }
  let out = m.combine(base, over, prefix="tel")
  assert_eq(out.service_name, "beta")
  assert_eq(out.otlp_protocol, "grpc")
  assert_true(m.names().contains("tel.service_name"))
}
