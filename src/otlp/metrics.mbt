// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub using @meter {
  type DataPoint,
  type Exemplar,
  type Metric,
  type MetricKind,
  type Point,
  type Temporality,
  temporality_code,
}

///|
/// Encode metrics as an OTLP/JSON `ExportMetricsServiceRequest`, the body
/// `POST /v1/metrics` takes.
pub fn encode_metrics(
  metrics : Array[Metric],
  resource~ : Resource = unknown_service,
  scope~ : Scope = moonbit_scope,
) -> String {
  let w = JsonWriter::new()
  w.open_object()
  w.name("resourceMetrics")
  w.open_array()
  w.open_object()
  w.name("resource")
  write_resource(w, resource)
  w.name("scopeMetrics")
  w.open_array()
  w.open_object()
  w.name("scope")
  write_scope(w, scope)
  w.name("metrics")
  w.open_array()
  for metric in metrics {
    write_metric(w, metric)
  }
  w.close_array()
  w.close_object()
  w.close_array()
  w.close_object()
  w.close_array()
  w.close_object()
  w.text()
}

///|
fn write_metric(w : JsonWriter, metric : Metric) -> Unit {
  w.open_object()
  w.name("name")
  w.string(metric.name)
  if metric.description != "" {
    w.name("description")
    w.string(metric.description)
  }
  if metric.unit != "" {
    w.name("unit")
    w.string(metric.unit)
  }
  match metric.kind {
    Gauge => {
      w.name("gauge")
      write_points(w, metric.points)
    }
    Sum(temporality~, monotonic~) => {
      w.name("sum")
      w.open_object()
      w.name("dataPoints")
      write_data_points(w, metric.points)
      w.name("aggregationTemporality")
      w.raw(temporality_code(temporality).to_string())
      if monotonic {
        w.name("isMonotonic")
        w.boolean(true)
      }
      w.close_object()
    }
    Histogram(temporality~) => {
      w.name("histogram")
      w.open_object()
      w.name("dataPoints")
      write_data_points(w, metric.points)
      w.name("aggregationTemporality")
      w.raw(temporality_code(temporality).to_string())
      w.close_object()
    }
    ExponentialHistogram(temporality~) => {
      w.name("exponentialHistogram")
      w.open_object()
      w.name("dataPoints")
      write_data_points(w, metric.points)
      w.name("aggregationTemporality")
      w.raw(temporality_code(temporality).to_string())
      w.close_object()
    }
    Summary => {
      w.name("summary")
      write_points(w, metric.points)
    }
  }
  w.close_object()
}

///|
fn write_points(w : JsonWriter, points : Array[DataPoint]) -> Unit {
  w.open_object()
  w.name("dataPoints")
  write_data_points(w, points)
  w.close_object()
}

///|
fn write_data_points(w : JsonWriter, points : Array[DataPoint]) -> Unit {
  w.open_array()
  for point in points {
    write_data_point(w, point)
  }
  w.close_array()
}

///|
fn write_data_point(w : JsonWriter, data : DataPoint) -> Unit {
  w.open_object()
  if !data.attributes.is_empty() {
    w.name("attributes")
    write_attributes(w, data.attributes)
  }
  match data.start {
    Some(start) => {
      w.name("startTimeUnixNano")
      w.int64(start)
    }
    None => ()
  }
  w.name("timeUnixNano")
  w.int64(data.time)
  match data.point {
    AsDouble(value) => {
      w.name("asDouble")
      w.double(value)
    }
    AsInt(value) => {
      w.name("asInt")
      w.int64(value)
    }
    Buckets(bounds~, counts~, sum~, count~, min~, max~) => {
      w.name("count")
      w.int64(count)
      w.name("sum")
      w.double(sum)
      w.name("bucketCounts")
      w.open_array()
      for bucket in counts {
        w.int64(bucket)
      }
      w.close_array()
      w.name("explicitBounds")
      w.open_array()
      for bound in bounds {
        w.double(bound)
      }
      w.close_array()
      match min {
        Some(value) => {
          w.name("min")
          w.double(value)
        }
        None => ()
      }
      match max {
        Some(value) => {
          w.name("max")
          w.double(value)
        }
        None => ()
      }
    }
    ExponentialBuckets(
      scale~,
      zero_count~,
      positive_offset~,
      positive_counts~,
      negative_offset~,
      negative_counts~,
      sum~,
      count~,
      min~,
      max~,
    ) => {
      w.name("scale")
      w.raw(scale.to_string())
      w.name("zeroCount")
      w.int64(zero_count)
      w.name("positive")
      write_exponential_buckets(w, positive_offset, positive_counts)
      w.name("negative")
      write_exponential_buckets(w, negative_offset, negative_counts)
      w.name("count")
      w.int64(count)
      w.name("sum")
      w.double(sum)
      match min {
        Some(value) => {
          w.name("min")
          w.double(value)
        }
        None => ()
      }
      match max {
        Some(value) => {
          w.name("max")
          w.double(value)
        }
        None => ()
      }
    }
    Quantiles(quantiles~, sum~, count~) => {
      w.name("count")
      w.int64(count)
      w.name("sum")
      w.double(sum)
      w.name("quantileValues")
      w.open_array()
      for quantile in quantiles {
        w.open_object()
        w.name("quantile")
        w.double(quantile.0)
        w.name("value")
        w.double(quantile.1)
        w.close_object()
      }
      w.close_array()
    }
  }
  if !data.exemplars.is_empty() {
    w.name("exemplars")
    w.open_array()
    for exemplar in data.exemplars {
      write_exemplar(w, exemplar)
    }
    w.close_array()
  }
  if data.flags != 0 {
    w.name("flags")
    w.raw(data.flags.to_string())
  }
  w.close_object()
}

///|
fn write_exponential_buckets(
  w : JsonWriter,
  offset : Int32,
  counts : Array[Int64],
) -> Unit {
  w.open_object()
  w.name("offset")
  w.raw(offset.to_string())
  w.name("bucketCounts")
  w.open_array()
  for count in counts {
    w.int64(count)
  }
  w.close_array()
  w.close_object()
}

///|
fn write_exemplar(w : JsonWriter, exemplar : Exemplar) -> Unit {
  w.open_object()
  if !exemplar.attributes.is_empty() {
    w.name("filteredAttributes")
    write_attributes(w, exemplar.attributes)
  }
  w.name("timeUnixNano")
  w.int64(exemplar.time)
  w.name("asDouble")
  w.double(exemplar.value)
  match (exemplar.trace_id, exemplar.span_id) {
    (Some(trace_id), Some(span_id)) => {
      w.name("traceId")
      w.string(@base16.encode(trace_id[:]))
      w.name("spanId")
      w.string(@base16.encode(span_id[:]))
    }
    _ => ()
  }
  w.close_object()
}
