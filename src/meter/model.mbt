// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Whether a data point counts from the start of the process or since the last
/// export (`Delta` = 1, `Cumulative` = 2 in OTLP).
#derive(Eq, Debug)
pub(all) enum Temporality {
  Delta
  Cumulative
}

///|
pub extend Temporality with Eq::{equal, not_equal}

///|
pub extend Temporality with Debug::{to_repr}

///|
/// One measurement of one point.
#derive(Eq, Debug)
pub(all) enum Point {
  AsDouble(Double)
  AsInt(Int64)
  Buckets(
    bounds~ : Array[Double],
    counts~ : Array[Int64],
    sum~ : Double,
    count~ : Int64,
    min~ : Double?,
    max~ : Double?,
  )
  ExponentialBuckets(
    scale~ : Int32,
    zero_count~ : Int64,
    positive_offset~ : Int32,
    positive_counts~ : Array[Int64],
    negative_offset~ : Int32,
    negative_counts~ : Array[Int64],
    sum~ : Double,
    count~ : Int64,
    min~ : Double?,
    max~ : Double?,
  )
  Quantiles(quantiles~ : Array[(Double, Double)], sum~ : Double, count~ : Int64)
}

///|
pub extend Point with Eq::{equal, not_equal}

///|
pub extend Point with Debug::{to_repr}

///|
/// A sample kept beside an aggregate, optionally linked to a trace.
#derive(Eq, Debug)
pub(all) struct Exemplar {
  time : Int64
  value : Double
  attributes : Array[(String, @trace.Value)]
  trace_id : Bytes?
  span_id : Bytes?
}

///|
pub extend Exemplar with Eq::{equal, not_equal}

///|
pub extend Exemplar with Debug::{to_repr}

///|
/// A metric point carrying attributes, timestamps, value, and exemplars.
#derive(Eq, Debug)
pub(all) struct DataPoint {
  attributes : Array[(String, @trace.Value)]
  start : Int64?
  time : Int64
  point : Point
  exemplars : Array[Exemplar]
  flags : Int32
}

///|
pub extend DataPoint with Eq::{equal, not_equal}

///|
pub extend DataPoint with Debug::{to_repr}

///|
/// Which OTLP instrument a metric is exported as.
#derive(Eq, Debug)
pub(all) enum MetricKind {
  Gauge
  Sum(temporality~ : Temporality, monotonic~ : Bool)
  Histogram(temporality~ : Temporality)
  ExponentialHistogram(temporality~ : Temporality)
  Summary
}

///|
pub extend MetricKind with Eq::{equal, not_equal}

///|
pub extend MetricKind with Debug::{to_repr}

///|
/// One metric family and all points measured under it.
#derive(Eq, Debug)
pub(all) struct Metric {
  name : String
  description : String
  unit : String
  kind : MetricKind
  points : Array[DataPoint]
}

///|
pub extend Metric with Eq::{equal, not_equal}

///|
pub extend Metric with Debug::{to_repr}

///|
/// OTLP numeric encoding for aggregation temporality.
pub fn temporality_code(temporality : Temporality) -> Int32 {
  match temporality {
    Delta => 1
    Cumulative => 2
  }
}

///|
/// What produced the telemetry: the service, the host, the deployment.
#derive(Eq, Debug)
pub(all) struct Resource {
  attributes : Array[(String, @trace.Value)]
}

///|
pub extend Resource with Eq::{equal, not_equal}

///|
pub extend Resource with Debug::{to_repr}

///|
/// Default resource with `service.name = "unknown_service"`.
pub let unknown_service : Resource = {
  attributes: [("service.name", @trace.Str("unknown_service"))],
}

///|
pub fn Resource::new(attributes~ : Array[(String, @trace.Value)]) -> Resource {
  { attributes, }
}

///|
pub fn Resource::of_service(name : String) -> Resource {
  { attributes: [("service.name", @trace.Str(name))], }
}

///|
pub fn Resource::with_attribute(
  self : Resource,
  key : String,
  value : @trace.Value,
) -> Resource {
  { attributes: upsert_attr(self.attributes, key, value), }
}

///|
pub fn Resource::get(self : Resource, key : String) -> @trace.Value? {
  for attribute in self.attributes {
    if attribute.0 == key {
      return Some(attribute.1)
    }
  }
  None
}

///|
/// The instrumentation scope: which library produced the telemetry.
#derive(Eq, Debug)
pub(all) struct Scope {
  name : String
  version : String?
  attributes : Array[(String, @trace.Value)]
}

///|
pub extend Scope with Eq::{equal, not_equal}

///|
pub extend Scope with Debug::{to_repr}

///|
/// Default instrumentation scope for this library.
pub let moonbit_scope : Scope = {
  name: "moonbitstack/moontel",
  version: None,
  attributes: [],
}

///|
pub fn Scope::new(
  name~ : String,
  version? : String,
  attributes~ : Array[(String, @trace.Value)] = [],
) -> Scope {
  { name, version, attributes, }
}

///|
/// Where finished metrics go.
pub(open) trait MetricSink {
  fn accept(Self, Metric) -> Unit
}

///|
/// Keeps metrics in memory in arrival order.
pub struct MetricRecorder {
  metrics : Ref[Array[Metric]]
}

///|
pub fn MetricRecorder::new() -> MetricRecorder {
  { metrics: Ref([]), }
}

///|
pub impl MetricSink for MetricRecorder with fn accept(self, metric) {
  self.metrics.val.push(metric)
}

///|
pub extend MetricRecorder with MetricSink::{accept}

///|
pub fn MetricRecorder::metrics(self : MetricRecorder) -> Array[Metric] {
  self.metrics.val.copy()
}

///|
pub fn MetricRecorder::len(self : MetricRecorder) -> Int32 {
  self.metrics.val.length()
}

///|
pub fn MetricRecorder::take(self : MetricRecorder) -> Array[Metric] {
  let taken = self.metrics.val
  self.metrics.val = []
  taken
}

///|
fn upsert_attr(
  attributes : Array[(String, @trace.Value)],
  key : String,
  value : @trace.Value,
) -> Array[(String, @trace.Value)] {
  let out : Array[(String, @trace.Value)] = []
  let mut replaced = false
  for attribute in attributes {
    if attribute.0 == key {
      out.push((key, value))
      replaced = true
    } else {
      out.push(attribute)
    }
  }
  if !replaced {
    out.push((key, value))
  }
  out
}
