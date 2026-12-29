// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Hook invoked when a span starts and when it finishes.
///
/// Mirrors the OpenTelemetry `SpanProcessor` contract so callers can attach
/// enrichment, redaction, metrics, or custom forwarding without wrapping `Tracer`.
pub(open) trait SpanProcessor {
  /// Called synchronously when a recording span starts.
  fn on_start(Self, Span) -> Unit
  /// Called synchronously when a recording span finishes.
  fn on_end(Self, SpanData) -> Unit
  /// Flush any buffered spans.
  fn flush(Self) -> Unit
}

///|
/// A processor that forwards every ended span directly to a `Sink`.
pub struct SimpleProcessor {
  sink : &Sink
}

///|
pub fn SimpleProcessor::new(sink~ : &Sink) -> SimpleProcessor {
  { sink, }
}

///|
pub impl SpanProcessor for SimpleProcessor with fn on_start(_, _) {
  ()
}

///|
pub impl SpanProcessor for SimpleProcessor with fn on_end(self, span) {
  self.sink.accept(span)
}

///|
pub impl SpanProcessor for SimpleProcessor with fn flush(_) {
  ()
}

///|
pub extend SimpleProcessor with SpanProcessor::{on_start, on_end, flush}

///|
/// Runs several processors in order for each span lifecycle event.
pub struct CompositeProcessor {
  processors : Array[&SpanProcessor]
}

///|
pub fn CompositeProcessor::new(
  processors : Array[&SpanProcessor],
) -> CompositeProcessor {
  { processors, }
}

///|
pub impl SpanProcessor for CompositeProcessor with fn on_start(self, span) {
  for processor in self.processors {
    processor.on_start(span)
  }
}

///|
pub impl SpanProcessor for CompositeProcessor with fn on_end(self, span) {
  for processor in self.processors {
    processor.on_end(span)
  }
}

///|
pub impl SpanProcessor for CompositeProcessor with fn flush(self) {
  for processor in self.processors {
    processor.flush()
  }
}

///|
pub extend CompositeProcessor with SpanProcessor::{on_start, on_end, flush}
