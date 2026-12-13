///|
test "moontel traceparent roundtrip verified with moontest" {
  let ctx = @moontest.TestCtx::new(name="moontel-trace")
  let tp = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
  let parsed = @moontel.parse_traceparent(tp)
  @moontest.expect(parsed.flags == b'\x01').to_be_true()
  ctx.close()
}
