// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Span export: a `@trace.Sink` that queues finished spans and posts to
/// `/v1/traces`.
pub struct TraceExporter {
  outbox : Outbox[@trace.SpanData]
}

///|
pub fn TraceExporter::new(
  transport~ : &Transport,
  endpoint~ : String = "http://localhost:4318",
  headers~ : Array[(String, String)] = [],
  resource~ : Resource = unknown_service,
  scope~ : Scope = moonbit_scope,
  policy~ : BatchPolicy = otlp_batch,
  encoding~ : &Encoding = json,
  limits~ : BodyLimits = recommended_body_limits,
  backoff~ : Backoff = otlp_backoff,
  attempts~ : Int32 = 5,
  now~ : () -> Int64,
  rand~ : (Int32) -> Bytes,
  pause~ : async (Int64) -> Unit = pause_milliseconds,
  spool? : &Spool,
) -> TraceExporter {
  let encode = fn(spans : Array[@trace.SpanData]) {
    encoding.traces(spans, resource, scope)
  }
  {
    outbox: {
      transport,
      url: signal_url(endpoint, "/v1/traces"),
      headers: with_content_type(headers, encoding.format()),
      encode,
      encoding,
      policy,
      limits,
      backoff,
      attempts,
      pause,
      now,
      rand,
      batch: Batch::new(policy~),
      lock: @async.Mutex::Mutex(),
      stats: Ref(no_stats),
      spool,
    },
  }
}

///|
pub impl @trace.Sink for TraceExporter with fn accept(self, span) {
  if span.sampled() {
    self.outbox.enqueue(span)
  }
}

///|
pub extend TraceExporter with @trace.Sink::{accept}

///|
pub fn TraceExporter::waiting(self : TraceExporter) -> Int32 {
  self.outbox.waiting()
}

///|
pub fn TraceExporter::stats(self : TraceExporter) -> Stats {
  self.outbox.stats()
}

///|
pub async fn TraceExporter::flush(self : TraceExporter) -> Report {
  self.outbox.flush_all()
}

///|
pub async fn TraceExporter::tick(self : TraceExporter) -> Report {
  self.outbox.flush_due()
}

///|
pub async fn TraceExporter::run(self : TraceExporter) -> Unit {
  while true {
    @async.sleep(self.outbox.policy.delay.to_int())
    self.outbox.flush_due() |> ignore
  }
}

///|
/// Log export: a `@log.Sink` that queues records and posts to `/v1/logs`.
pub struct LogsExporter {
  outbox : Outbox[@log.LogRecord]
}

///|
pub fn LogsExporter::new(
  transport~ : &Transport,
  endpoint~ : String = "http://localhost:4318",
  headers~ : Array[(String, String)] = [],
  resource~ : Resource = unknown_service,
  scope~ : Scope = moonbit_scope,
  policy~ : BatchPolicy = otlp_batch,
  encoding~ : &Encoding = json,
  limits~ : BodyLimits = recommended_body_limits,
  backoff~ : Backoff = otlp_backoff,
  attempts~ : Int32 = 5,
  now~ : () -> Int64,
  rand~ : (Int32) -> Bytes,
  pause~ : async (Int64) -> Unit = pause_milliseconds,
  spool? : &Spool,
) -> LogsExporter {
  let encode = fn(records : Array[@log.LogRecord]) {
    encoding.logs(records, resource, scope)
  }
  {
    outbox: {
      transport,
      url: signal_url(endpoint, "/v1/logs"),
      headers: with_content_type(headers, encoding.format()),
      encode,
      encoding,
      policy,
      limits,
      backoff,
      attempts,
      pause,
      now,
      rand,
      batch: Batch::new(policy~),
      lock: @async.Mutex::Mutex(),
      stats: Ref(no_stats),
      spool,
    },
  }
}

///|
pub impl @log.Sink for LogsExporter with fn accept(self, record) {
  self.outbox.enqueue(record)
}

///|
pub extend LogsExporter with @log.Sink::{accept}

///|
pub fn LogsExporter::waiting(self : LogsExporter) -> Int32 {
  self.outbox.waiting()
}

///|
pub fn LogsExporter::stats(self : LogsExporter) -> Stats {
  self.outbox.stats()
}

///|
pub async fn LogsExporter::flush(self : LogsExporter) -> Report {
  self.outbox.flush_all()
}

///|
pub async fn LogsExporter::tick(self : LogsExporter) -> Report {
  self.outbox.flush_due()
}

///|
pub async fn LogsExporter::run(self : LogsExporter) -> Unit {
  while true {
    @async.sleep(self.outbox.policy.delay.to_int())
    self.outbox.flush_due() |> ignore
  }
}

///|
/// Metric export: posts metric families to `/v1/metrics`.
pub struct MetricsExporter {
  outbox : Outbox[Metric]
}

///|
pub fn MetricsExporter::new(
  transport~ : &Transport,
  endpoint~ : String = "http://localhost:4318",
  headers~ : Array[(String, String)] = [],
  resource~ : Resource = unknown_service,
  scope~ : Scope = moonbit_scope,
  policy~ : BatchPolicy = otlp_batch,
  encoding~ : &Encoding = json,
  limits~ : BodyLimits = recommended_body_limits,
  backoff~ : Backoff = otlp_backoff,
  attempts~ : Int32 = 5,
  now~ : () -> Int64,
  rand~ : (Int32) -> Bytes,
  pause~ : async (Int64) -> Unit = pause_milliseconds,
  spool? : &Spool,
) -> MetricsExporter {
  let encode = fn(metrics : Array[Metric]) {
    encoding.metrics(metrics, resource, scope)
  }
  {
    outbox: {
      transport,
      url: signal_url(endpoint, "/v1/metrics"),
      headers: with_content_type(headers, encoding.format()),
      encode,
      encoding,
      policy,
      limits,
      backoff,
      attempts,
      pause,
      now,
      rand,
      batch: Batch::new(policy~),
      lock: @async.Mutex::Mutex(),
      stats: Ref(no_stats),
      spool,
    },
  }
}

///|
pub fn MetricsExporter::record(self : MetricsExporter, metric : Metric) -> Unit {
  self.outbox.enqueue(metric)
}

///|
pub fn MetricsExporter::waiting(self : MetricsExporter) -> Int32 {
  self.outbox.waiting()
}

///|
pub fn MetricsExporter::stats(self : MetricsExporter) -> Stats {
  self.outbox.stats()
}

///|
pub async fn MetricsExporter::flush(self : MetricsExporter) -> Report {
  self.outbox.flush_all()
}

///|
pub async fn MetricsExporter::tick(self : MetricsExporter) -> Report {
  self.outbox.flush_due()
}

///|
pub async fn MetricsExporter::run(self : MetricsExporter) -> Unit {
  while true {
    @async.sleep(self.outbox.policy.delay.to_int())
    self.outbox.flush_due() |> ignore
  }
}

///|
fn with_content_type(
  headers : Array[(String, String)],
  format : BodyFormat,
) -> Array[(String, String)] {
  let out = headers.filter(header => header.0.to_lower() != "content-type")
  out.push(("Content-Type", format.media_type()))
  out
}
