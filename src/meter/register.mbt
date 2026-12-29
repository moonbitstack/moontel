// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct Registration {
  name : String
  description : String
  unit : String
  kind : InstrumentKind
  bounds : Array[Double]
  scale : Int32
  max_buckets : Int32
  observe : ((Observer) -> Unit)?
}

///|
fn Meter::register(self : Meter, spec : Registration) -> Int32 raise Refused {
  validate_name(spec.name)
  match spec.kind {
    Histogram => validate_bounds(spec.bounds, spec.name)
    _ => ()
  }
  let folded = spec.name.to_lower()
  for i in 0..<self.provider.instruments.val.length() {
    let instrument = self.provider.instruments.val[i]
    if instrument.name.to_lower() == folded {
      if instrument.kind != spec.kind {
        raise Refused::Conflict(
          name=spec.name,
          got=instrument.kind,
          want=spec.kind,
        )
      }
      return i
    }
  }
  let instrument : Instrument = {
    name: spec.name,
    description: spec.description,
    unit: spec.unit,
    kind: spec.kind,
    bounds: spec.bounds,
    max_buckets: spec.max_buckets,
    limits: self.provider.limits,
    temporality: self.provider.temporality,
    exemplar: self.provider.exemplar,
    current: self.provider.current,
    now: self.provider.now,
    start: self.provider.start,
    observe: spec.observe,
    streams: [],
    dropped: Ref(0),
  }
  let resolved : Instrument = {
    ..instrument,
    streams: instrument.resolve_streams(self.provider.views, spec.scale),
  }
  self.provider.instruments.val.push(resolved)
  self.provider.instruments.val.length() - 1
}

///|
fn Instrument::resolve_streams(
  self : Instrument,
  views : Array[View],
  scale : Int32,
) -> Array[Stream] {
  let streams : Array[Stream] = []
  let mut dropped = false
  for view in views {
    if view.selects(self.name, self.kind) {
      let aggregation = match (view.aggregation, self.kind) {
        (Some(ExplicitBuckets(_) | ExponentialBuckets(..)), kind) =>
          if is_observable_kind(kind) {
            self.default_aggregation(scale)
          } else {
            view.aggregation.unwrap()
          }
        (Some(aggregation), _) => aggregation
        (None, _) => self.default_aggregation(scale)
      }
      match aggregation {
        Drop => dropped = true
        aggregation =>
          streams.push({
            name: view.name.unwrap_or(self.name),
            description: view.description.unwrap_or(self.description),
            aggregation,
            attribute_keys: view.attribute_keys,
            series: [],
          })
      }
    }
  }
  if streams.is_empty() && !dropped {
    streams.push({
      name: self.name,
      description: self.description,
      aggregation: self.default_aggregation(scale),
      attribute_keys: None,
      series: [],
    })
  }
  streams
}

///|
fn Instrument::default_aggregation(
  self : Instrument,
  scale : Int32,
) -> Aggregation {
  match self.kind {
    Histogram => ExplicitBuckets(bounds=self.bounds)
    ExponentialHistogram =>
      ExponentialBuckets(scale~, max_buckets=self.max_buckets)
    kind => default_aggregation(kind, self.bounds, self.max_buckets)
  }
}

///|
fn is_observable_kind(kind : InstrumentKind) -> Bool {
  match kind {
    ObservableCounter | ObservableUpDownCounter | ObservableGauge => true
    _ => false
  }
}

///|
fn clamp_scale(scale : Int32) -> Int32 {
  if scale > max_exponential_scale {
    max_exponential_scale
  } else if scale < min_exponential_scale {
    min_exponential_scale
  } else {
    scale
  }
}

///|
fn clamp_buckets(max_buckets : Int32) -> Int32 {
  if max_buckets < 2 {
    2
  } else if max_buckets > max_exponential_buckets {
    max_exponential_buckets
  } else {
    max_buckets
  }
}
