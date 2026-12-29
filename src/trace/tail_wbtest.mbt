// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn make_trace_id(seed : Byte) -> Bytes {
  Bytes::makei(16, i => if i == 15 { seed } else { b'\x01' })
}

///|
fn make_span_data(
  trace_id : Bytes,
  start : Int64,
  end : Int64,
  status : Status,
  name : String,
) -> SpanData {
  {
    context: TraceContext::new(
      trace_id~,
      span_id=Bytes::make(8, b'\x02'),
      flags=sampled_flag,
    ),
    parent: None,
    name,
    kind: Server,
    start,
    end,
    attributes: [],
    events: [],
    links: [],
    status,
    dropped: dropped_nothing,
  }
}

///|
test "tail sampler retains 100% of error and slow traces and bounds buffer" {
  let recorder = Recorder::new()
  let tail = TailSampler::new(
    sink=recorder,
    max_traces=3,
    slow_threshold_ns=500L,
    base_ratio=0.0,
  )
  // Trace 1: healthy and fast -> dropped on eviction
  tail.accept(make_span_data(make_trace_id(b'\x01'), 0L, 10L, Ok, "fast"))
  // Trace 2: has error -> retained
  tail.accept(
    make_span_data(make_trace_id(b'\x02'), 0L, 10L, Error("boom"), "err"),
  )
  // Trace 3: slow -> retained
  tail.accept(make_span_data(make_trace_id(b'\x03'), 0L, 900L, Ok, "slow"))
  // Trace 4: triggers eviction of trace 1
  tail.accept(make_span_data(make_trace_id(b'\x04'), 0L, 5L, Ok, "fast2"))
  assert_eq(tail.stats().active_traces, 3)
  assert_eq(tail.stats().evicted, 1L)
  tail.flush()
  assert_eq(tail.stats().retained, 2L)
  assert_eq(tail.stats().dropped, 2L)
  assert_eq(recorder.len(), 2)
}

///|
test "adaptive sampler lowers rate after high volume window and encodes ot=th" {
  let adaptive = AdaptiveSampler::new(
    target_per_window=10.0,
    min_rate=0.05,
    max_rate=1.0,
    alpha=0.5,
  )
  let tid = make_trace_id(b'\x05')
  for _ in 0..<100 {
    ignore(
      adaptive.should_sample({
        parent: None,
        trace_id: tid,
        name: "op",
        kind: Server,
      }),
    )
  }
  adaptive.rotate()
  let rate = adaptive.rate_of("op")
  assert_true(rate < 1.0 && rate >= 0.05)
  let state = tracestate_with_threshold(empty_trace_state, 0.5)
  assert_eq(state.get("ot"), Some("th:8000"))
}

///|
test "composite processor forwards on_end to sink" {
  let rec1 = Recorder::new()
  let rec2 = Recorder::new()
  let proc = CompositeProcessor::new([
    SimpleProcessor::new(sink=rec1),
    SimpleProcessor::new(sink=rec2),
  ])
  let span = make_span_data(make_trace_id(b'\x09'), 0L, 10L, Ok, "op")
  proc.on_end(span)
  proc.flush()
  assert_eq(rec1.len(), 1)
  assert_eq(rec2.len(), 1)
}
