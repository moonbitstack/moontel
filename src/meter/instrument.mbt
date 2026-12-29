// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A monotonic sum: `add` may only go up.
pub struct Counter {
  provider : MeterProvider
  index : Int32
}

///|
/// A sum that may go up or down.
pub struct UpDownCounter {
  provider : MeterProvider
  index : Int32
}

///|
/// A distribution over explicit buckets.
pub struct Histogram {
  provider : MeterProvider
  index : Int32
}

///|
/// A distribution whose buckets adapt to the measurements.
pub struct ExponentialHistogram {
  provider : MeterProvider
  index : Int32
}

///|
/// The last value set, rather than a sum of values.
pub struct Gauge {
  provider : MeterProvider
  index : Int32
}

///|
/// A monotonic sum whose value is reported when the metrics are collected.
pub struct ObservableCounter {
  provider : MeterProvider
  index : Int32
}

///|
/// A sum either sign of which is reported when the metrics are collected.
pub struct ObservableUpDownCounter {
  provider : MeterProvider
  index : Int32
}

///|
/// A value reported when the metrics are collected.
pub struct ObservableGauge {
  provider : MeterProvider
  index : Int32
}

///|
/// What an observable instrument's callback writes through.
pub struct Observer {
  provider : MeterProvider
  index : Int32
}

///|
fn Counter::handle(self : Counter) -> Instrument {
  self.provider.instruments.val[self.index]
}

///|
fn UpDownCounter::handle(self : UpDownCounter) -> Instrument {
  self.provider.instruments.val[self.index]
}

///|
fn Histogram::handle(self : Histogram) -> Instrument {
  self.provider.instruments.val[self.index]
}

///|
fn ExponentialHistogram::handle(self : ExponentialHistogram) -> Instrument {
  self.provider.instruments.val[self.index]
}

///|
fn Gauge::handle(self : Gauge) -> Instrument {
  self.provider.instruments.val[self.index]
}

///|
/// Add a non-negative amount. Negative or non-finite values are ignored.
pub fn Counter::add(
  self : Counter,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if value < 0.0 || !finite(value) {
    return
  }
  self.handle().write(value, attributes, at, context, observed=false)
}

///|
/// Add one.
pub fn Counter::inc(
  self : Counter,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  self.add(1.0, attributes~, at?, context?)
}

///|
/// Add a positive or negative amount. Only non-finite values are ignored.
pub fn UpDownCounter::add(
  self : UpDownCounter,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if !finite(value) {
    return
  }
  self.handle().write(value, attributes, at, context, observed=false)
}

///|
/// Replace the value of this series.
pub fn Gauge::set(
  self : Gauge,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if !finite(value) {
    return
  }
  self.handle().write(value, attributes, at, context, observed=false)
}

///|
/// Record one measurement into the bucket whose upper bound contains it.
pub fn Histogram::record(
  self : Histogram,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if !finite(value) {
    return
  }
  self.handle().write(value, attributes, at, context, observed=false)
}

///|
/// Record one measurement into the exponential bucket that contains it.
pub fn ExponentialHistogram::record(
  self : ExponentialHistogram,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if !finite(value) {
    return
  }
  self.handle().write(value, attributes, at, context, observed=false)
}

///|
/// Report the value of this series as it stands now.
pub fn Observer::observe(
  self : Observer,
  value : Double,
  attributes~ : Attributes = empty_attributes,
  at? : Int64,
  context? : @trace.TraceContext,
) -> Unit {
  if !finite(value) {
    return
  }
  self.provider.instruments.val[self.index].write(
    value,
    attributes,
    at,
    context,
    observed=true,
  )
}
