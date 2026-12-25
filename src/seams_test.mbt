// End-to-end verification of all five open extension seams across traces,
// metrics, logs, sampling, and context propagation.

///|
struct CustomSampler {
  allow_prefix : String
}

///|
impl @trace.Sampler for CustomSampler with fn should_sample(self, req) {
  if req.name.has_prefix(self.allow_prefix) {
    @trace.Decision::RecordAndSample
  } else {
    @trace.Decision::Drop
  }
}

///|
impl @trace.Sampler for CustomSampler with fn description(self) {
  "CustomSampler(" + self.allow_prefix + ")"
}

///|
struct CustomSpanSink {
  names : Array[String]
}

///|
impl @trace.Sink for CustomSpanSink with fn accept(self, span) {
  self.names.push(span.name)
}

///|
struct CustomMetricSink {
  metrics : Array[String]
}

///|
impl @otlp.MetricSink for CustomMetricSink with fn accept(self, metric) {
  self.metrics.push(metric.name)
}

///|
struct CustomLogSink {
  messages : Array[String]
}

///|
impl @log.Sink for CustomLogSink with fn accept(self, rec) {
  match rec.body {
    @trace.Value::Str(s) => self.messages.push(s)
    _ => self.messages.push("non-str")
  }
}

///|
struct CustomPropagator {
  header : String
}

///|
impl @propagate.Propagator for CustomPropagator with fn fields(self) {
  [self.header]
}

///|
impl @propagate.Propagator for CustomPropagator with fn extract(self, headers) {
  let mut found : String? = None
  for pair in headers {
    if pair.0.to_lower() == self.header {
      found = Some(pair.1)
    }
  }
  let bag = match found {
    Some(v) =>
      @propagate.empty_baggage.add({
        key: self.header,
        value: v,
        properties: [],
      })
    None => @propagate.empty_baggage
  }
  { context: None, baggage: bag, }
}

///|
impl @propagate.Propagator for CustomPropagator with fn inject(
  self,
  headers,
  carrier,
) {
  let out = headers.copy()
  match carrier.baggage.get(self.header) {
    Some(v) => out.push((self.header, v))
    None => ()
  }
  out
}

///|
fn det_rand(n : Int32) -> Bytes {
  Bytes::makei(n, i => ((i + 1) & 0xff).to_byte())
}

///|
test "open seams: custom Sampler, trace Sink, MetricSink, log Sink, and Propagator interoperate" {
  let span_sink = CustomSpanSink::{ names: [], }
  let tracer = @trace.Tracer::new(rand=det_rand, sink=span_sink, sampler=CustomSampler::{
    allow_prefix: "api.",
  })
  let kept = tracer.start("api.checkout", at=1000L)
  kept.finish(at=2000L)
  let dropped = tracer.start("health.ping", at=3000L)
  dropped.finish(at=4000L)
  assert_eq(span_sink.names, ["api.checkout"])

  let metric_sink = CustomMetricSink::{ metrics: [], }
  let mp = @meter.MeterProvider::new(
    sink=metric_sink,
    now=fn() { 5000L },
    start=0L,
  )
  let m = mp.meter(name="shop")
  let c = m.counter("orders.total")
  c.add(3.0, at=5000L)
  ignore(mp.emit(at=5000L))
  assert_eq(metric_sink.metrics, ["orders.total"])

  let log_sink = CustomLogSink::{ messages: [], }
  let logger = @log.Logger::new(sink=log_sink, now=fn() { 6000L }).inside(kept)
  logger.info("checkout ok")
  assert_eq(log_sink.messages, ["checkout ok"])

  let comp : &@propagate.Propagator = @moontel.composite_propagator([
    @moontel.w3c_propagator,
    CustomPropagator::{ header: "x-tenant", },
  ])
  let extracted = comp.extract([
    ("traceparent", "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
    ("x-tenant", "acme"),
  ])
  assert_true(extracted.context is Some(_))
  assert_eq(extracted.baggage.get("x-tenant"), Some("acme"))
  let injected = comp.inject([], extracted)
  assert_true(injected.contains(("x-tenant", "acme")))
}
