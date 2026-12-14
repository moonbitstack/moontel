///|
fn main {
  // 1. Extract trace context via W3C Propagator contract
  let ex = @propagate.Propagator::extract(@propagate.w3c_propagator, [
    ("traceparent", "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
  ])
  // 2. Collect OTel LogRecords via @log.Recorder + @moonlog_bridge.Bridge
  let recorder = @log.Recorder::new()
  let mut bridge = @moonlog_bridge.Bridge::new(
    sink=recorder,
    now=() => 1_700_000_000_000_000_000L,
    scope="checkout",
  )
  if ex.context is Some(tc) {
    bridge = bridge.with_context(tc)
  }
  let record = @moonlog.Record::of(@moonlog.info, "checkout", "order accepted")
    .set("order_id", @moonlog.Value::of_long(42L))
    .stamped(1_700_000_000_000_000_000L)
  ignore(bridge.write({ record, line: "INFO order accepted", }))
  let records = recorder.records()
  let otlp_json = @otlp.encode_logs(records)
  let has_body = otlp_json.contains("order accepted")
  println(
    "moontel 07-logs-bridge: records=\{records.length()} otlp_has_body=\{has_body}",
  )
}
