// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn exemplars_of(
  series : Series,
  value : Double,
  at : Int64,
  context : @trace.TraceContext?,
  attributes : Attributes,
  filter : ExemplarFilter,
  limits : MeterLimits,
) -> Array[Exemplar] {
  let previous = series.exemplars.copy()
  if limits.exemplars <= 0 {
    return previous
  }
  let keep = match (filter, context) {
    (AlwaysOff, _) => false
    (TraceBased, Some(context)) => context.sampled() && context.is_valid()
    (TraceBased, None) => false
    (AlwaysOn, _) => true
  }
  if !keep {
    return previous
  }
  let (trace_id, span_id) = match context {
    Some(context) => (Some(context.trace_id), Some(context.span_id))
    None => ((None : Bytes?), (None : Bytes?))
  }
  previous.push({
    time: at,
    value,
    attributes: attributes.to_array(),
    trace_id,
    span_id,
  })
  keep_latest(previous, limits.exemplars)
}

///|
fn keep_latest(values : Array[Exemplar], keep : Int32) -> Array[Exemplar] {
  let begin = if values.length() > keep { values.length() - keep } else { 0 }
  let recent : Array[Exemplar] = []
  for i in begin..<values.length() {
    recent.push(values[i])
  }
  recent
}

///|
fn bounded_attributes(
  attributes : Attributes,
  limits : MeterLimits,
) -> Attributes {
  let normalized = normalize(attributes.entries)
  let kept : Array[(String, @trace.Value)] = []
  for entry in normalized.entries {
    if kept.length() >= limits.attributes {
      break
    }
    kept.push((entry.0, truncate(entry.1, limits.attribute_value_length)))
  }
  { entries: kept, }
}

///|
fn filter_attributes(
  attributes : Attributes,
  keys : Array[String],
) -> Attributes {
  let kept : Array[(String, @trace.Value)] = []
  for entry in attributes.entries {
    for key in keys {
      if key == entry.0 {
        kept.push(entry)
        break
      }
    }
  }
  { entries: kept, }
}

///|
fn truncate(value : @trace.Value, limit : Int32?) -> @trace.Value {
  match (value, limit) {
    (@trace.Str(text), Some(n)) if text.length() > n =>
      @trace.Str(text.exact_view(start=0, end=n).to_owned())
    (@trace.Strs(texts), Some(n)) =>
      @trace.Strs(
        texts.map(text => {
          if text.length() > n {
            text.exact_view(start=0, end=n).to_owned()
          } else {
            text
          }
        }),
      )
    _ => value
  }
}

///|
fn Instrument::to_metrics(self : Instrument, at : Int64) -> Array[Metric] {
  let metrics : Array[Metric] = []
  for stream in self.streams {
    metrics.push({
      name: stream.name,
      description: stream.description,
      unit: self.unit,
      kind: metric_kind(stream.aggregation, self.kind, self.temporality),
      points: self.points_of(stream, at),
    })
  }
  metrics
}

///|
fn Instrument::points_of(
  self : Instrument,
  stream : Stream,
  at : Int64,
) -> Array[DataPoint] {
  let points : Array[DataPoint] = []
  for series in stream.series {
    let start = if stream.aggregation == LastValue {
      None
    } else if self.temporality == Delta {
      Some(series.start)
    } else {
      Some(self.start)
    }
    points.push({
      attributes: series.attributes.to_array(),
      start,
      time: at,
      point: reported_point(series, stream.aggregation, self),
      exemplars: series.exemplars.copy(),
      flags: 0,
    })
  }
  points
}

///|
fn reported_point(
  series : Series,
  aggregation : Aggregation,
  instrument : Instrument,
) -> Point {
  if !instrument.is_observable() || instrument.temporality != Delta {
    return series.point
  }
  match (aggregation, series.point) {
    (Sum, AsDouble(total)) => {
      let previous = match series.reported {
        Some(previous) => previous
        None => 0.0
      }
      AsDouble(total - previous)
    }
    _ => series.point
  }
}

///|
fn metric_kind(
  aggregation : Aggregation,
  kind : InstrumentKind,
  temporality : Temporality,
) -> MetricKind {
  match aggregation {
    Sum =>
      Sum(
        temporality~,
        monotonic=match kind {
          Counter | ObservableCounter => true
          _ => false
        },
      )
    LastValue => Gauge
    ExplicitBuckets(_) => Histogram(temporality~)
    ExponentialBuckets(_) => ExponentialHistogram(temporality~)
    Drop => Gauge
  }
}

///|
fn Instrument::reset(self : Instrument) -> Unit {
  for i in 0..<self.streams.length() {
    let stream = self.streams[i]
    if self.is_observable() {
      for j in 0..<stream.series.length() {
        let series = stream.series[j]
        let reported = match series.point {
          AsDouble(value) => Some(value)
          _ => series.reported
        }
        stream.series[j] = { ..series, exemplars: [], reported, }
      }
    } else {
      stream.series.clear()
    }
  }
}
