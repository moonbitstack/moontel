// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "cardinality limit routes excess series into otel.metric.overflow" {
  let recorder = MetricRecorder::new()
  let limits : MeterLimits = {
    series: 2,
    attributes: 128,
    attribute_value_length: None,
    exemplars: 1,
  }
  let provider = MeterProvider::new(
    sink=recorder,
    now=() => 0L,
    limits~,
    start=1L,
  )
  let counter = provider.meter(name="overflow-test").counter("req")
  counter.add(
    1.0,
    attributes=Attributes::new(entries=[("k", @trace.Str("a"))]),
    at=10L,
  )
  counter.add(
    1.0,
    attributes=Attributes::new(entries=[("k", @trace.Str("b"))]),
    at=10L,
  )
  counter.add(
    3.0,
    attributes=Attributes::new(entries=[("k", @trace.Str("c"))]),
    at=10L,
  )
  counter.add(
    2.0,
    attributes=Attributes::new(entries=[("k", @trace.Str("d"))]),
    at=10L,
  )
  assert_eq(provider.dropped(), 2)
  let collected = provider.collect(at=20L)
  assert_eq(collected.length(), 1)
  assert_eq(collected[0].points.length(), 3)
  let overflow = collected[0].points[2]
  assert_eq(overflow.attributes, [("otel.metric.overflow", @trace.Bool(true))])
  assert_eq(overflow.point, AsDouble(5.0))
}
