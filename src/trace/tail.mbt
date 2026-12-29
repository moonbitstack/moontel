// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Counters reported by `TailSampler`.
#derive(Eq, Debug)
pub(all) struct TailStats {
  retained : Int64
  dropped : Int64
  evicted : Int64
  active_traces : Int32
}

///|
pub extend TailStats with Eq::{equal, not_equal}

///|
pub extend TailStats with Debug::{to_repr}

///|
struct TraceBucket {
  trace_id : Bytes
  spans : Array[SpanData]
  has_error : Ref[Bool]
  slow : Ref[Bool]
  matched : Ref[Bool]
}

///|
/// Bounded Sans-I/O tail sampler that buffers spans by `trace_id` before deciding
/// whether to emit or discard each trace.
///
/// Traces containing any `Status::Error` span, any span with duration >=
/// `slow_threshold_ns`, or any span matching `keep` are retained at 100%. All
/// remaining healthy fast traces are sampled deterministically by `base_ratio`.
/// Memory is strictly bounded by `max_traces`.
pub struct TailSampler {
  sink : &Sink
  max_traces : Int32
  slow_threshold_ns : Int64
  base_ratio : Double
  keep : (SpanData) -> Bool
  order : Array[String]
  buckets : Map[String, TraceBucket]
  retained : Ref[Int64]
  dropped : Ref[Int64]
  evicted : Ref[Int64]
}

///|
fn keep_none(_ : SpanData) -> Bool {
  false
}

///|
pub fn TailSampler::new(
  sink~ : &Sink,
  max_traces~ : Int32 = 1024,
  slow_threshold_ns~ : Int64 = 1_000_000_000L,
  base_ratio~ : Double = 0.1,
  keep~ : (SpanData) -> Bool = keep_none,
) -> TailSampler {
  {
    sink,
    max_traces: if max_traces < 1 {
      1
    } else {
      max_traces
    },
    slow_threshold_ns: if slow_threshold_ns < 0L {
      0L
    } else {
      slow_threshold_ns
    },
    base_ratio: clamp_unit(base_ratio),
    keep,
    order: [],
    buckets: {},
    retained: Ref(0L),
    dropped: Ref(0L),
    evicted: Ref(0L),
  }
}

///|
/// Accept one finished span into the bounded trace buffer.
pub impl Sink for TailSampler with fn accept(self, span) {
  let key = @base16.encode(span.context.trace_id[:])
  let bucket = match self.buckets.get(key) {
    Some(existing) => existing
    None => {
      if self.order.length() >= self.max_traces {
        self.evict_oldest()
      }
      let fresh : TraceBucket = {
        trace_id: span.context.trace_id,
        spans: [],
        has_error: Ref(false),
        slow: Ref(false),
        matched: Ref(false),
      }
      self.order.push(key)
      self.buckets[key] = fresh
      fresh
    }
  }
  bucket.spans.push(span)
  if span.status is Error(_) {
    bucket.has_error.val = true
  }
  if span.duration() >= self.slow_threshold_ns {
    bucket.slow.val = true
  }
  if (self.keep)(span) {
    bucket.matched.val = true
  }
}

///|
pub extend TailSampler with Sink::{accept}

///|
/// Decide and flush every buffered trace to the downstream sink.
pub fn TailSampler::flush(self : TailSampler) -> Unit {
  for key in self.order {
    match self.buckets.get(key) {
      Some(bucket) => self.decide_and_emit(bucket) |> ignore
      None => ()
    }
  }
  self.order.clear()
  self.buckets.clear()
}

///|
/// Decide and flush one trace by its `trace_id`, returning `true` if retained.
pub fn TailSampler::complete(self : TailSampler, trace_id : Bytes) -> Bool {
  let key = @base16.encode(trace_id[:])
  match self.buckets.get(key) {
    None => false
    Some(bucket) => {
      let keep = self.decide_and_emit(bucket)
      self.buckets.remove(key)
      self.remove_order(key)
      keep
    }
  }
}

///|
/// Current buffer and decision counters.
pub fn TailSampler::stats(self : TailSampler) -> TailStats {
  {
    retained: self.retained.val,
    dropped: self.dropped.val,
    evicted: self.evicted.val,
    active_traces: self.order.length(),
  }
}

///|
fn TailSampler::evict_oldest(self : TailSampler) -> Unit {
  guard !self.order.is_empty() else { return }
  let oldest_key = self.order.remove(0)
  match self.buckets.get(oldest_key) {
    Some(bucket) => {
      self.evicted.val = self.evicted.val + 1L
      self.decide_and_emit(bucket) |> ignore
      self.buckets.remove(oldest_key)
    }
    None => ()
  }
}

///|
fn TailSampler::decide_and_emit(
  self : TailSampler,
  bucket : TraceBucket,
) -> Bool {
  let keep = bucket.has_error.val ||
    bucket.slow.val ||
    bucket.matched.val ||
    self.sampled_by_ratio(bucket.trace_id)
  if keep {
    self.retained.val = self.retained.val + 1L
    for span in bucket.spans {
      self.sink.accept(span)
    }
  } else {
    self.dropped.val = self.dropped.val + 1L
  }
  keep
}

///|
fn TailSampler::sampled_by_ratio(self : TailSampler, trace_id : Bytes) -> Bool {
  if self.base_ratio >= 1.0 {
    return true
  }
  if self.base_ratio <= 0.0 {
    return false
  }
  let bound : Int64 = (self.base_ratio * 9223372036854775808.0).to_int64()
  sample_point(trace_id) < bound
}

///|
fn TailSampler::remove_order(self : TailSampler, key : String) -> Unit {
  for i in 0..<self.order.length() {
    if self.order[i] == key {
      self.order.remove(i) |> ignore
      return
    }
  }
}
