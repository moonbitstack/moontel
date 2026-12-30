// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Sans-I/O OpenTelemetry SDK configuration supporting `Preset < Env < Override`
/// layering from standard `OTEL_*` environment variables.
#derive(Eq, Debug)
pub(all) struct TelConfig {
  service_name : String
  resource_attributes : Array[(String, String)]
  sampler : String
  sampler_arg : String
  propagators : Array[String]
  otlp_endpoint : String
  otlp_headers : Array[(String, String)]
  otlp_protocol : String
  otlp_compression : String
  bsp_max_queue_size : Int32
  bsp_max_export_batch_size : Int32
  bsp_schedule_delay_ms : Int64
  bsp_export_timeout_ms : Int64
}

///|
pub extend TelConfig with Eq::{equal, not_equal}

///|
pub extend TelConfig with Debug::{to_repr}

///|
/// Default OpenTelemetry SDK configuration preset.
pub let default_config : TelConfig = {
  service_name: "unknown_service",
  resource_attributes: [],
  sampler: "parentbased_always_on",
  sampler_arg: "",
  propagators: ["tracecontext", "baggage"],
  otlp_endpoint: "http://localhost:4318",
  otlp_headers: [],
  otlp_protocol: "http/protobuf",
  otlp_compression: "none",
  bsp_max_queue_size: 2048,
  bsp_max_export_batch_size: 512,
  bsp_schedule_delay_ms: 5000L,
  bsp_export_timeout_ms: 30000L,
}

///|
/// Parse standard `OTEL_*` variables from an injected environment map.
pub fn TelConfig::from_env(env : Map[String, String]) -> TelConfig {
  let resource_attributes = match env.get("OTEL_RESOURCE_ATTRIBUTES") {
    Some(raw) => parse_kv_list(raw)
    None => []
  }
  let mut service_name = default_config.service_name
  for pair in resource_attributes {
    if pair.0 == "service.name" && pair.1 != "" {
      service_name = pair.1
    }
  }
  match env.get("OTEL_SERVICE_NAME") {
    Some(name) if name != "" => service_name = name
    _ => ()
  }
  let propagators = match env.get("OTEL_PROPAGATORS") {
    Some(raw) if raw != "" => parse_csv(raw)
    _ => default_config.propagators.copy()
  }
  let otlp_headers = match env.get("OTEL_EXPORTER_OTLP_HEADERS") {
    Some(raw) => parse_kv_list(raw)
    None => []
  }
  {
    service_name,
    resource_attributes,
    sampler: env
    .get("OTEL_TRACES_SAMPLER")
    .unwrap_or(default_config.sampler)
    .to_lower(),
    sampler_arg: env
    .get("OTEL_TRACES_SAMPLER_ARG")
    .unwrap_or(default_config.sampler_arg),
    propagators,
    otlp_endpoint: env
    .get("OTEL_EXPORTER_OTLP_ENDPOINT")
    .unwrap_or(default_config.otlp_endpoint),
    otlp_headers,
    otlp_protocol: env
    .get("OTEL_EXPORTER_OTLP_PROTOCOL")
    .unwrap_or(default_config.otlp_protocol)
    .to_lower(),
    otlp_compression: env
    .get("OTEL_EXPORTER_OTLP_COMPRESSION")
    .unwrap_or(default_config.otlp_compression)
    .to_lower(),
    bsp_max_queue_size: parse_pos_int(
      env.get("OTEL_BSP_MAX_QUEUE_SIZE"),
      default_config.bsp_max_queue_size,
    ),
    bsp_max_export_batch_size: parse_pos_int(
      env.get("OTEL_BSP_MAX_EXPORT_BATCH_SIZE"),
      default_config.bsp_max_export_batch_size,
    ),
    bsp_schedule_delay_ms: parse_pos_int(
      env.get("OTEL_BSP_SCHEDULE_DELAY"),
      default_config.bsp_schedule_delay_ms.to_int(),
    ).to_int64(),
    bsp_export_timeout_ms: parse_pos_int(
      env.get("OTEL_BSP_EXPORT_TIMEOUT"),
      default_config.bsp_export_timeout_ms.to_int(),
    ).to_int64(),
  }
}

///|
/// Overlay explicit overrides on top of `self` (`Preset < Config < Flat`).
pub fn TelConfig::merge(self : TelConfig, overlay : TelConfig) -> TelConfig {
  let m = @moonknob.Merge::new(@moonknob.Wins::Extra)
  {
    service_name: m.pick(
      "service_name",
      self.service_name,
      if overlay.service_name != default_config.service_name {
        Some(overlay.service_name)
      } else {
        None
      },
    ),
    resource_attributes: m.pick(
      "resource_attributes",
      self.resource_attributes,
      if overlay.resource_attributes.is_empty() {
        None
      } else {
        Some(overlay.resource_attributes)
      },
    ),
    sampler: m.pick(
      "sampler",
      self.sampler,
      if overlay.sampler != default_config.sampler {
        Some(overlay.sampler)
      } else {
        None
      },
    ),
    sampler_arg: m.pick(
      "sampler_arg",
      self.sampler_arg,
      if overlay.sampler_arg != "" {
        Some(overlay.sampler_arg)
      } else {
        None
      },
    ),
    propagators: m.pick(
      "propagators",
      self.propagators,
      if overlay.propagators != default_config.propagators {
        Some(overlay.propagators)
      } else {
        None
      },
    ),
    otlp_endpoint: m.pick(
      "otlp_endpoint",
      self.otlp_endpoint,
      if overlay.otlp_endpoint != default_config.otlp_endpoint {
        Some(overlay.otlp_endpoint)
      } else {
        None
      },
    ),
    otlp_headers: m.pick(
      "otlp_headers",
      self.otlp_headers,
      if overlay.otlp_headers.is_empty() {
        None
      } else {
        Some(overlay.otlp_headers)
      },
    ),
    otlp_protocol: m.pick(
      "otlp_protocol",
      self.otlp_protocol,
      if overlay.otlp_protocol != default_config.otlp_protocol {
        Some(overlay.otlp_protocol)
      } else {
        None
      },
    ),
    otlp_compression: m.pick(
      "otlp_compression",
      self.otlp_compression,
      if overlay.otlp_compression != default_config.otlp_compression {
        Some(overlay.otlp_compression)
      } else {
        None
      },
    ),
    bsp_max_queue_size: m.pick(
      "bsp_max_queue_size",
      self.bsp_max_queue_size,
      if overlay.bsp_max_queue_size != default_config.bsp_max_queue_size {
        Some(overlay.bsp_max_queue_size)
      } else {
        None
      },
    ),
    bsp_max_export_batch_size: m.pick(
      "bsp_max_export_batch_size",
      self.bsp_max_export_batch_size,
      if overlay.bsp_max_export_batch_size !=
        default_config.bsp_max_export_batch_size {
        Some(overlay.bsp_max_export_batch_size)
      } else {
        None
      },
    ),
    bsp_schedule_delay_ms: m.pick(
      "bsp_schedule_delay_ms",
      self.bsp_schedule_delay_ms,
      if overlay.bsp_schedule_delay_ms != default_config.bsp_schedule_delay_ms {
        Some(overlay.bsp_schedule_delay_ms)
      } else {
        None
      },
    ),
    bsp_export_timeout_ms: m.pick(
      "bsp_export_timeout_ms",
      self.bsp_export_timeout_ms,
      if overlay.bsp_export_timeout_ms != default_config.bsp_export_timeout_ms {
        Some(overlay.bsp_export_timeout_ms)
      } else {
        None
      },
    ),
  }
}

///|
pub impl @moonknob.Mergeable for TelConfig with fn merge_into(
  self,
  other,
  merge,
  prefix,
) {
  {
    service_name: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "service_name"),
      self.service_name,
      Some(other.service_name),
    ),
    resource_attributes: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "resource_attributes"),
      self.resource_attributes,
      Some(other.resource_attributes),
    ),
    sampler: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "sampler"),
      self.sampler,
      Some(other.sampler),
    ),
    sampler_arg: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "sampler_arg"),
      self.sampler_arg,
      Some(other.sampler_arg),
    ),
    propagators: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "propagators"),
      self.propagators,
      Some(other.propagators),
    ),
    otlp_endpoint: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "otlp_endpoint"),
      self.otlp_endpoint,
      Some(other.otlp_endpoint),
    ),
    otlp_headers: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "otlp_headers"),
      self.otlp_headers,
      Some(other.otlp_headers),
    ),
    otlp_protocol: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "otlp_protocol"),
      self.otlp_protocol,
      Some(other.otlp_protocol),
    ),
    otlp_compression: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "otlp_compression"),
      self.otlp_compression,
      Some(other.otlp_compression),
    ),
    bsp_max_queue_size: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "bsp_max_queue_size"),
      self.bsp_max_queue_size,
      Some(other.bsp_max_queue_size),
    ),
    bsp_max_export_batch_size: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "bsp_max_export_batch_size"),
      self.bsp_max_export_batch_size,
      Some(other.bsp_max_export_batch_size),
    ),
    bsp_schedule_delay_ms: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "bsp_schedule_delay_ms"),
      self.bsp_schedule_delay_ms,
      Some(other.bsp_schedule_delay_ms),
    ),
    bsp_export_timeout_ms: merge.pick(
      @moonknob.Merge::scoped_name(prefix, "bsp_export_timeout_ms"),
      self.bsp_export_timeout_ms,
      Some(other.bsp_export_timeout_ms),
    ),
  }
}

///|
/// Three-layer (`Preset < Config < Flat`) resolution for `TelConfig`.
#callsite(autofill(loc))
pub fn TelConfig::resolve(
  base? : TelConfig,
  service_name? : String,
  resource_attributes? : Array[(String, String)],
  sampler? : String,
  sampler_arg? : String,
  propagators? : Array[String],
  otlp_endpoint? : String,
  otlp_headers? : Array[(String, String)],
  otlp_protocol? : String,
  otlp_compression? : String,
  bsp_max_queue_size? : Int32,
  bsp_max_export_batch_size? : Int32,
  bsp_schedule_delay_ms? : Int64,
  bsp_export_timeout_ms? : Int64,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[TelConfig] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> TelConfig {
  let m = @moonknob.Merge::new(wins)
  let b = base.unwrap_or(default_config)
  let merged : TelConfig = {
    service_name: m.pick("service_name", b.service_name, service_name),
    resource_attributes: m.pick(
      "resource_attributes",
      b.resource_attributes,
      resource_attributes,
    ),
    sampler: m.pick("sampler", b.sampler, sampler),
    sampler_arg: m.pick("sampler_arg", b.sampler_arg, sampler_arg),
    propagators: m.pick("propagators", b.propagators, propagators),
    otlp_endpoint: m.pick("otlp_endpoint", b.otlp_endpoint, otlp_endpoint),
    otlp_headers: m.pick("otlp_headers", b.otlp_headers, otlp_headers),
    otlp_protocol: m.pick("otlp_protocol", b.otlp_protocol, otlp_protocol),
    otlp_compression: m.pick(
      "otlp_compression",
      b.otlp_compression,
      otlp_compression,
    ),
    bsp_max_queue_size: m.pick(
      "bsp_max_queue_size",
      b.bsp_max_queue_size,
      bsp_max_queue_size,
    ),
    bsp_max_export_batch_size: m.pick(
      "bsp_max_export_batch_size",
      b.bsp_max_export_batch_size,
      bsp_max_export_batch_size,
    ),
    bsp_schedule_delay_ms: m.pick(
      "bsp_schedule_delay_ms",
      b.bsp_schedule_delay_ms,
      bsp_schedule_delay_ms,
    ),
    bsp_export_timeout_ms: m.pick(
      "bsp_export_timeout_ms",
      b.bsp_export_timeout_ms,
      bsp_export_timeout_ms,
    ),
  }
  m.settle(clash, b, merged, "TelConfig", loc~)
}

///|
fn parse_csv(raw : String) -> Array[String] {
  let out : Array[String] = []
  for part in raw.split(",") {
    let trimmed = part.trim(chars=" \t").to_owned()
    if trimmed != "" {
      out.push(trimmed.to_lower())
    }
  }
  out
}

///|
fn parse_kv_list(raw : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for part in raw.split(",") {
    let trimmed = part.trim(chars=" \t")
    match trimmed.find("=") {
      Some(idx) => {
        let key = trimmed
          .exact_view(start=0, end=idx)
          .trim(chars=" \t")
          .to_owned()
        let val = trimmed
          .exact_view(start=idx + 1, end=trimmed.length())
          .trim(chars=" \t")
          .to_owned()
        if key != "" {
          out.push((key, val))
        }
      }
      None => ()
    }
  }
  out
}

///|
fn parse_pos_int(raw : String?, fallback : Int32) -> Int32 {
  match raw {
    None => fallback
    Some(text) => {
      let s = text.trim(chars=" \t")
      if s.length() == 0 {
        return fallback
      }
      let mut acc = 0
      for i in 0..<s.length() {
        let c = s[i].to_int()
        if c < 0x30 || c > 0x39 {
          return fallback
        }
        acc = acc * 10 + (c - 0x30)
      }
      if acc > 0 {
        acc
      } else {
        fallback
      }
    }
  }
}
