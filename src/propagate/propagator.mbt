///|
/// Open contract for extracting and injecting distributed trace context and baggage
/// across carrier headers (W3C Trace Context, B3, or custom propagators).
pub(open) trait Propagator {
  fn fields(Self) -> Array[String]
  fn extract(Self, Array[(String, String)]) -> Extracted
  fn inject(Self, Array[(String, String)], Extracted) -> Array[(String, String)]
}

///|
/// Built-in W3C `traceparent` / `tracestate` / `baggage` propagator.
pub(all) struct W3cPropagator {}

///|
pub let w3c_propagator : W3cPropagator = W3cPropagator::{ }

///|
pub impl Propagator for W3cPropagator with fn fields(_self) {
  [traceparent_header, tracestate_header, baggage_header]
}

///|
pub impl Propagator for W3cPropagator with fn extract(_self, headers) {
  extract(headers)
}

///|
pub impl Propagator for W3cPropagator with fn inject(_self, headers, ex) {
  inject(headers, ex)
}

///|
/// Composes multiple `Propagator`s in order (`extract` keeps first non-empty
/// context and merges baggage; `inject` writes every propagator's fields).
pub struct CompositePropagator {
  propagators : Array[&Propagator]
}

///|
pub fn composite_propagator(
  propagators : Array[&Propagator],
) -> CompositePropagator {
  { propagators, }
}

///|
pub impl Propagator for CompositePropagator with fn fields(self) {
  let out : Array[String] = []
  for p in self.propagators {
    for f in p.fields() {
      if !out.contains(f) {
        out.push(f)
      }
    }
  }
  out
}

///|
pub impl Propagator for CompositePropagator with fn extract(self, headers) {
  let mut ctx : @trace.TraceContext? = None
  let mut bag = empty_baggage
  for p in self.propagators {
    let ex = p.extract(headers)
    if ctx is None {
      ctx = ex.context
    }
    for m in ex.baggage.members {
      bag = bag.add(m)
    }
  }
  { context: ctx, baggage: bag, }
}

///|
pub impl Propagator for CompositePropagator with fn inject(self, headers, ex) {
  let mut out = headers
  for p in self.propagators {
    out = p.inject(out, ex)
  }
  out
}
