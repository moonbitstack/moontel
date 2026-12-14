///|
priv struct TenantHeaderPropagator {
  header : String
}

///|
impl Propagator for TenantHeaderPropagator with fn fields(self) {
  [self.header]
}

///|
impl Propagator for TenantHeaderPropagator with fn extract(self, headers) {
  let mut bag = empty_baggage
  for h in headers {
    if h.0.to_lower() == self.header.to_lower() {
      bag = bag.add({ key: self.header, value: h.1, properties: [], })
    }
  }
  { context: None, baggage: bag, }
}

///|
impl Propagator for TenantHeaderPropagator with fn inject(self, headers, ex) {
  let out = headers.copy()
  match ex.baggage.get(self.header) {
    Some(v) => out.push((self.header, v))
    None => ()
  }
  out
}

///|
test "W3cPropagator and CompositePropagator compose custom propagators" {
  let comp = composite_propagator([
    w3c_propagator,
    TenantHeaderPropagator::{ header: "x-tenant", },
  ])
  let fields = Propagator::fields(comp)
  assert_true(fields.contains(traceparent_header))
  assert_true(fields.contains("x-tenant"))
  let headers = [
    ("traceparent", "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
    ("x-tenant", "acme"),
  ]
  let ex = Propagator::extract(comp, headers)
  assert_true(ex.context is Some(_))
  assert_eq(ex.baggage.get("x-tenant"), Some("acme"))
  let injected = Propagator::inject(comp, [], ex)
  assert_true(injected.length() >= 2)
}
