// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One `/v1/metrics` protobuf request body.
pub fn encode_metrics(
  metrics : Array[@otlp.Metric],
  resource~ : @otlp.Resource = @otlp.unknown_service,
  scope~ : @otlp.Scope = @otlp.moonbit_scope,
) -> Bytes {
  let scope_metrics = ScopeMetrics::new()
  scope_metrics.scope = Some(scope_message(scope))
  fill(
    scope_metrics.metrics,
    metrics.map(metric_message),
    messages(() => Metric::new()),
  )
  let resource_metrics = ResourceMetrics::new()
  resource_metrics.resource = Some(resource_message(resource))
  fill(
    resource_metrics.scope_metrics,
    [scope_metrics],
    messages(() => ScopeMetrics::new()),
  )
  let request = ExportMetricsServiceRequest::new()
  fill(
    request.resource_metrics,
    [resource_metrics],
    messages(() => ResourceMetrics::new()),
  )
  encoded(request)
}

///|
fn metric_message(metric : @otlp.Metric) -> Metric {
  let message = Metric::new()
  message.set_name(metric.name)
  if metric.description != "" {
    message.set_description(metric.description)
  }
  if metric.unit != "" {
    message.set_unit(metric.unit)
  }
  message.data = match metric.kind {
    @meter.MetricKind::Gauge => {
      let gauge = Gauge::new()
      fill(
        gauge.data_points,
        metric.points.map(number_point),
        messages(() => NumberDataPoint::new()),
      )
      Metric_Data::Gauge(gauge)
    }
    @meter.MetricKind::Sum(temporality~, monotonic~) => {
      let sum = Sum::new()
      fill(
        sum.data_points,
        metric.points.map(number_point),
        messages(() => NumberDataPoint::new()),
      )
      sum.set_aggregation_temporality(@otlp.temporality_code(temporality))
      sum.set_is_monotonic(monotonic)
      Metric_Data::Sum(sum)
    }
    @meter.MetricKind::Histogram(temporality~) => {
      let histogram = Histogram::new()
      fill(
        histogram.data_points,
        metric.points.map(histogram_point),
        messages(() => HistogramDataPoint::new()),
      )
      histogram.set_aggregation_temporality(@otlp.temporality_code(temporality))
      Metric_Data::Histogram(histogram)
    }
    @meter.MetricKind::ExponentialHistogram(temporality~) => {
      let histogram = ExponentialHistogram::new()
      fill(
        histogram.data_points,
        metric.points.map(exponential_point),
        messages(() => ExponentialHistogramDataPoint::new()),
      )
      histogram.set_aggregation_temporality(@otlp.temporality_code(temporality))
      Metric_Data::Exponential_histogram(histogram)
    }
    @meter.MetricKind::Summary => {
      let summary = Summary::new()
      fill(
        summary.data_points,
        metric.points.map(summary_point),
        messages(() => SummaryDataPoint::new()),
      )
      Metric_Data::Summary(summary)
    }
  }
  message
}

///|
fn number_point(data : @otlp.DataPoint) -> NumberDataPoint {
  let message = NumberDataPoint::new()
  match data.start {
    Some(start) =>
      message.set_start_time_unix_nano(start.reinterpret_as_uint64())
    None => ()
  }
  message.set_time_unix_nano(data.time.reinterpret_as_uint64())
  message.value = match data.point {
    @meter.AsDouble(number) => NumberDataPoint_Value::As_double(number)
    @meter.AsInt(number) => NumberDataPoint_Value::As_int(number)
    _ => abort("a gauge or sum point carries a number")
  }
  fill(
    message.exemplars,
    exemplars(data.exemplars),
    messages(() => Exemplar::new()),
  )
  if data.flags != 0 {
    message.set_flags(data.flags.reinterpret_as_uint())
  }
  fill(
    message.attributes,
    key_values(data.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn histogram_point(data : @otlp.DataPoint) -> HistogramDataPoint {
  let message = HistogramDataPoint::new()
  match data.start {
    Some(start) =>
      message.set_start_time_unix_nano(start.reinterpret_as_uint64())
    None => ()
  }
  message.set_time_unix_nano(data.time.reinterpret_as_uint64())
  match data.point {
    @meter.Buckets(bounds~, counts~, sum~, count~, min~, max~) => {
      message.set_count(count.reinterpret_as_uint64())
      message.set_sum(sum)
      fill(
        message.bucket_counts,
        counts.map(bucket => bucket.reinterpret_as_uint64()),
        @reflect.scalar_element(
          value => @reflect.Uint64(value),
          value => value.uint(),
          () => 0UL,
        ),
      )
      fill(
        message.explicit_bounds,
        bounds,
        @reflect.scalar_element(
          value => @reflect.Double(value),
          value => value.float(),
          () => 0.0,
        ),
      )
      match min {
        Some(value) => message.set_min(value)
        None => ()
      }
      match max {
        Some(value) => message.set_max(value)
        None => ()
      }
    }
    _ => abort("a histogram point carries buckets")
  }
  fill(
    message.exemplars,
    exemplars(data.exemplars),
    messages(() => Exemplar::new()),
  )
  if data.flags != 0 {
    message.set_flags(data.flags.reinterpret_as_uint())
  }
  fill(
    message.attributes,
    key_values(data.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn exponential_point(data : @otlp.DataPoint) -> ExponentialHistogramDataPoint {
  let message = ExponentialHistogramDataPoint::new()
  match data.start {
    Some(start) =>
      message.set_start_time_unix_nano(start.reinterpret_as_uint64())
    None => ()
  }
  message.set_time_unix_nano(data.time.reinterpret_as_uint64())
  match data.point {
    @meter.Point::ExponentialBuckets(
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
      message.set_scale(scale)
      message.set_zero_count(zero_count.reinterpret_as_uint64())
      message.set_count(count.reinterpret_as_uint64())
      message.set_sum(sum)
      message.positive = Some(bucket_run(positive_offset, positive_counts))
      message.negative = Some(bucket_run(negative_offset, negative_counts))
      match min {
        Some(value) => message.set_min(value)
        None => ()
      }
      match max {
        Some(value) => message.set_max(value)
        None => ()
      }
    }
    _ => abort("an exponential histogram point carries exponential buckets")
  }
  fill(
    message.exemplars,
    exemplars(data.exemplars),
    messages(() => Exemplar::new()),
  )
  if data.flags != 0 {
    message.set_flags(data.flags.reinterpret_as_uint())
  }
  fill(
    message.attributes,
    key_values(data.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn bucket_run(
  offset : Int32,
  counts : Array[Int64],
) -> ExponentialHistogramDataPoint_Buckets {
  let message = ExponentialHistogramDataPoint_Buckets::new()
  message.set_offset(offset)
  fill(
    message.bucket_counts,
    counts.map(count => count.reinterpret_as_uint64()),
    @reflect.scalar_element(
      value => @reflect.Uint64(value),
      value => value.uint(),
      () => 0UL,
    ),
  )
  message
}

///|
fn summary_point(data : @otlp.DataPoint) -> SummaryDataPoint {
  let message = SummaryDataPoint::new()
  match data.start {
    Some(start) =>
      message.set_start_time_unix_nano(start.reinterpret_as_uint64())
    None => ()
  }
  message.set_time_unix_nano(data.time.reinterpret_as_uint64())
  match data.point {
    @meter.Quantiles(quantiles~, sum~, count~) => {
      message.set_count(count.reinterpret_as_uint64())
      message.set_sum(sum)
      fill(
        message.quantile_values,
        quantiles.map(pair => {
          let value = SummaryDataPoint_ValueAtQuantile::new()
          value.set_quantile(pair.0)
          value.set_value(pair.1)
          value
        }),
        messages(() => SummaryDataPoint_ValueAtQuantile::new()),
      )
    }
    _ => abort("a summary point carries quantiles")
  }
  if data.flags != 0 {
    message.set_flags(data.flags.reinterpret_as_uint())
  }
  fill(
    message.attributes,
    key_values(data.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn exemplars(values : Array[@otlp.Exemplar]) -> Array[Exemplar] {
  values.map(value => {
    let message = Exemplar::new()
    message.set_time_unix_nano(value.time.reinterpret_as_uint64())
    message.value = Exemplar_Value::As_double(value.value)
    match value.span_id {
      Some(span_id) => message.set_span_id(span_id)
      None => ()
    }
    match value.trace_id {
      Some(trace_id) => message.set_trace_id(trace_id)
      None => ()
    }
    fill(
      message.filtered_attributes,
      key_values(value.attributes),
      messages(() => KeyValue::new()),
    )
    message
  })
}
