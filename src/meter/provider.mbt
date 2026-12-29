// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Where instruments are registered and where their accumulations are collected.
pub struct MeterProvider {
  sink : &MetricSink
  now : () -> Int64
  temporality : Temporality
  limits : MeterLimits
  exemplar : ExemplarFilter
  current : () -> @trace.TraceContext?
  views : Array[View]
  start : Int64
  instruments : Ref[Array[Instrument]]
}

///|
fn no_context() -> @trace.TraceContext? {
  None
}

///|
/// A provider writing finished metrics to `sink`, timed by `now`.
pub fn MeterProvider::new(
  sink~ : &MetricSink,
  now~ : () -> Int64,
  temporality~ : Temporality = Cumulative,
  limits~ : MeterLimits = meter_limits,
  exemplar~ : ExemplarFilter = TraceBased,
  current~ : () -> @trace.TraceContext? = no_context,
  views~ : Array[View] = [],
  start? : Int64,
) -> MeterProvider {
  {
    sink,
    now,
    temporality,
    limits,
    exemplar,
    current,
    views,
    start: start.unwrap_or(now()),
    instruments: Ref([]),
  }
}

///|
/// A meter naming the instrumentation scope its instruments belong to.
pub struct Meter {
  provider : MeterProvider
  scope : Scope
}

///|
/// The meter for one library or one part of a program.
pub fn MeterProvider::meter(
  self : MeterProvider,
  name~ : String,
  version? : String,
  attributes~ : Array[(String, @trace.Value)] = [],
) -> Meter {
  { provider: self, scope: Scope::new(name~, version?, attributes~), }
}

///|
/// The scope this meter names.
pub fn Meter::scope(self : Meter) -> Scope {
  self.scope
}

///|
/// A monotonic sum, written as the program runs.
pub fn Meter::counter(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
) -> Counter raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: Counter,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: None,
    }),
  }
}

///|
/// A sum that may go up or down.
pub fn Meter::up_down_counter(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
) -> UpDownCounter raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: UpDownCounter,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: None,
    }),
  }
}

///|
/// A distribution over explicit bucket boundaries.
pub fn Meter::histogram(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
  bounds~ : Array[Double] = default_buckets,
) -> Histogram raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: Histogram,
      bounds,
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: None,
    }),
  }
}

///|
/// A distribution whose buckets follow the measurements.
pub fn Meter::exponential_histogram(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
  scale? : Int32,
  max_buckets? : Int32,
) -> ExponentialHistogram raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: ExponentialHistogram,
      bounds: [],
      scale: clamp_scale(scale.unwrap_or(max_exponential_scale)),
      max_buckets: clamp_buckets(max_buckets.unwrap_or(max_exponential_buckets)),
      observe: None,
    }),
  }
}

///|
/// The most recent value of a series.
pub fn Meter::gauge(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
) -> Gauge raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: Gauge,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: None,
    }),
  }
}

///|
/// A monotonic sum reported at collection time.
pub fn Meter::observable_counter(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
  observe~ : (Observer) -> Unit,
) -> ObservableCounter raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: ObservableCounter,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: Some(observe),
    }),
  }
}

///|
/// A sum either sign of which is reported at collection time.
pub fn Meter::observable_up_down_counter(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
  observe~ : (Observer) -> Unit,
) -> ObservableUpDownCounter raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: ObservableUpDownCounter,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: Some(observe),
    }),
  }
}

///|
/// A value reported at collection time.
pub fn Meter::observable_gauge(
  self : Meter,
  name : String,
  description~ : String = "",
  unit~ : String = "",
  observe~ : (Observer) -> Unit,
) -> ObservableGauge raise Refused {
  {
    provider: self.provider,
    index: self.register({
      name,
      description,
      unit,
      kind: ObservableGauge,
      bounds: [],
      scale: max_exponential_scale,
      max_buckets: max_exponential_buckets,
      observe: Some(observe),
    }),
  }
}

///|
/// The metrics as they stand, dated `at`, in registration order.
pub fn MeterProvider::collect(
  self : MeterProvider,
  at~ : Int64,
) -> Array[Metric] {
  self.ask_callbacks()
  let metrics : Array[Metric] = []
  for instrument in self.instruments.val {
    for metric in instrument.to_metrics(at) {
      metrics.push(metric)
    }
  }
  metrics
}

///|
/// Collect and hand every metric to the sink.
pub fn MeterProvider::emit(self : MeterProvider, at~ : Int64) -> Array[Metric] {
  let metrics = self.collect(at~)
  for metric in metrics {
    self.sink.accept(metric)
  }
  if self.temporality == Delta {
    for instrument in self.instruments.val {
      instrument.reset()
    }
  }
  metrics
}

///|
fn MeterProvider::ask_callbacks(self : MeterProvider) -> Unit {
  let instruments = self.instruments.val.copy()
  for i in 0..<instruments.length() {
    match instruments[i].observe {
      Some(callback) => callback({ provider: self, index: i, })
      None => ()
    }
  }
}

///|
pub fn MeterProvider::temporality(self : MeterProvider) -> Temporality {
  self.temporality
}

///|
pub fn MeterProvider::limits(self : MeterProvider) -> MeterLimits {
  self.limits
}

///|
pub fn MeterProvider::exemplar_filter(self : MeterProvider) -> ExemplarFilter {
  self.exemplar
}

///|
pub fn MeterProvider::views(self : MeterProvider) -> Array[View] {
  self.views.copy()
}

///|
pub fn MeterProvider::len(self : MeterProvider) -> Int32 {
  self.instruments.val.length()
}

///|
pub fn MeterProvider::dropped(self : MeterProvider) -> Int32 {
  let mut total = 0
  for instrument in self.instruments.val {
    total = total + instrument.dropped()
  }
  total
}
