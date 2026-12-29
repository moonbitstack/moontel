// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "b3 64-bit multi-header upgrades cleanly to W3C traceparent" {
  let extracted = b3_propagator.extract([
    ("X-B3-TraceId", "463ac35c9f6413ad"),
    ("X-B3-SpanId", "a2fb4a1d1a96d312"),
    ("X-B3-Sampled", "1"),
  ])
  match extracted.context {
    Some(ctx) => {
      assert_true(ctx.sampled())
      assert_true(ctx.remote)
      let w3c = inject([], extracted)
      assert_eq(
        w3c[0].1,
        "00-0000000000000000463ac35c9f6413ad-a2fb4a1d1a96d312-01",
      )
    }
    None => fail("expected B3 context")
  }
}

///|
test "b3 single header round-trips" {
  let raw = "4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-1"
  let extracted = b3_single_propagator.extract([("b3", raw)])
  let headers = b3_single_propagator.inject([], extracted)
  assert_eq(headers, [("b3", raw)])
}

///|
test "jaeger header extracts trace context and uberctx baggage" {
  let extracted = jaeger_propagator.extract([
    ("uber-trace-id", "463ac35c9f6413ad:a2fb4a1d1a96d312:0:1"),
    ("uberctx-tenant", "acme%20corp"),
  ])
  match extracted.context {
    Some(ctx) => {
      assert_true(ctx.sampled())
      assert_eq(ctx.trace_id.length(), 16)
      assert_eq(ctx.span_id.length(), 8)
    }
    None => fail("expected Jaeger context")
  }
  assert_eq(extracted.baggage.get("tenant"), Some("acme corp"))
  let injected = jaeger_propagator.inject([], extracted)
  assert_true(injected.any(h => h.0 == "uber-trace-id"))
  assert_true(injected.any(h => h.0 == "uberctx-tenant" && h.1 == "acme corp"))
}
