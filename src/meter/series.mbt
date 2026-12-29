// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One series of one stream: its attribute set, start time, accumulated point,
/// and recent exemplars.
pub struct Series {
  attributes : Attributes
  key : String
  start : Int64
  point : Point
  exemplars : Array[Exemplar]
  reported : Double?
}

///|
/// One way of seeing an instrument: its name, aggregation, allowed attributes,
/// and accumulated series.
pub struct Stream {
  name : String
  description : String
  aggregation : Aggregation
  attribute_keys : Array[String]?
  series : Array[Series]
}

///|
/// Shared state behind all handles for one registered instrument name.
pub struct Instrument {
  name : String
  description : String
  unit : String
  kind : InstrumentKind
  bounds : Array[Double]
  max_buckets : Int32
  limits : MeterLimits
  temporality : Temporality
  exemplar : ExemplarFilter
  current : () -> @trace.TraceContext?
  now : () -> Int64
  start : Int64
  observe : ((Observer) -> Unit)?
  streams : Array[Stream]
  dropped : Ref[Int32]
}

///|
/// Overflow series attributes mandated by the OpenTelemetry Metrics SDK when
/// cardinality limits are reached.
let overflow_attributes : Attributes = {
  entries: [("otel.metric.overflow", @trace.Bool(true))],
}

///|
fn Instrument::dropped(self : Instrument) -> Int32 {
  self.dropped.val
}

///|
fn Instrument::is_observable(self : Instrument) -> Bool {
  match self.kind {
    ObservableCounter | ObservableUpDownCounter | ObservableGauge => true
    _ => false
  }
}

///|
/// Write one measurement into every stream of this instrument.
fn Instrument::write(
  self : Instrument,
  value : Double,
  attributes : Attributes,
  at : Int64?,
  context : @trace.TraceContext?,
  observed~ : Bool,
) -> Unit {
  let at = at.unwrap_or((self.now)())
  let bounded = bounded_attributes(attributes, self.limits)
  let context = match context {
    Some(context) => Some(context)
    None => (self.current)()
  }
  let mut accepted = false
  let mut overflowed = false
  for i in 0..<self.streams.length() {
    let stream = self.streams[i]
    let filtered = match stream.attribute_keys {
      Some(keys) => filter_attributes(bounded, keys)
      None => bounded
    }
    let (slot, hit_overflow) = stream.series_index_or_overflow(
      filtered,
      at,
      self.start,
      self.temporality,
      self.limits.series,
    )
    if hit_overflow {
      overflowed = true
    }
    match slot {
      None => ()
      Some(slot) => {
        if !hit_overflow {
          accepted = true
        }
        let series = stream.series[slot]
        let point = stream.next_point(series.point, value, observed)
        stream.series[slot] = {
          ..series,
          point,
          exemplars: exemplars_of(
            series,
            value,
            at,
            context,
            filtered,
            self.exemplar,
            self.limits,
          ),
        }
      }
    }
  }
  if overflowed || !accepted {
    self.dropped.val = self.dropped.val + 1
  }
}

///|
/// The point after one measurement.
fn Stream::next_point(
  self : Stream,
  point : Point,
  value : Double,
  observed : Bool,
) -> Point {
  match self.aggregation {
    Sum =>
      match point {
        AsDouble(previous) =>
          AsDouble(if observed { value } else { previous + value })
        other => other
      }
    LastValue => AsDouble(value)
    ExplicitBuckets(_) =>
      match point {
        Buckets(bounds~, counts~, sum~, count~, min~, max~) => {
          let slot = bucket_index(bounds, value)
          let next_counts = counts.copy()
          next_counts[slot] = next_counts[slot] + 1L
          Buckets(
            bounds~,
            counts=next_counts,
            sum=sum + value,
            count=count + 1L,
            min=least(min, value),
            max=greatest(max, value),
          )
        }
        other => other
      }
    ExponentialBuckets(max_buckets~, ..) =>
      exponential_record(point, value, max_buckets)
    Drop => point
  }
}

///|
fn least(current : Double?, value : Double) -> Double? {
  match current {
    Some(current) => Some(if value < current { value } else { current })
    None => Some(value)
  }
}

///|
fn greatest(current : Double?, value : Double) -> Double? {
  match current {
    Some(current) => Some(if value > current { value } else { current })
    None => Some(value)
  }
}

///|
/// Find the series for `attributes`, creating it if under `limit`. When full,
/// route the measurement into the single `otel.metric.overflow=true` series.
fn Stream::series_index_or_overflow(
  self : Stream,
  attributes : Attributes,
  at : Int64,
  start : Int64,
  temporality : Temporality,
  limit : Int32,
) -> (Int32?, Bool) {
  let key = attributes.identity()
  for i in 0..<self.series.length() {
    if self.series[i].key == key {
      return (Some(i), false)
    }
  }
  if self.series.length() < limit {
    let start = if temporality == Delta { at } else { start }
    self.series.push({
      attributes,
      key,
      start,
      point: initial_point(self.aggregation),
      exemplars: [],
      reported: None,
    })
    return (Some(self.series.length() - 1), false)
  }
  let overflow_key = overflow_attributes.identity()
  for i in 0..<self.series.length() {
    if self.series[i].key == overflow_key {
      return (Some(i), true)
    }
  }
  let start = if temporality == Delta { at } else { start }
  self.series.push({
    attributes: overflow_attributes,
    key: overflow_key,
    start,
    point: initial_point(self.aggregation),
    exemplars: [],
    reported: None,
  })
  (Some(self.series.length() - 1), true)
}

///|
fn initial_point(aggregation : Aggregation) -> Point {
  match aggregation {
    ExplicitBuckets(bounds~) =>
      Buckets(
        bounds=bounds.copy(),
        counts=empty_counts(bounds),
        sum=0.0,
        count=0L,
        min=None,
        max=None,
      )
    ExponentialBuckets(scale~, ..) => exponential_empty(scale)
    _ => AsDouble(0.0)
  }
}
