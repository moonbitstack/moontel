// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// What a span is about, from the point of view of the process that made it.
/// The kind is part of the sampling input and of what a backend draws, so it is
/// settled when the span starts.
#derive(Eq, Debug)
pub(all) enum SpanKind {
  Internal
  Server
  Client
  Producer
  Consumer
}

///|
pub extend SpanKind with Eq::{equal, not_equal}

///|
pub extend SpanKind with Debug::{to_repr}

///|
/// How the operation ended, as the caller judges it.
///
/// The three values form a total order, `Ok` above `Error` above `Unset`, and a
/// status is judged against that order rather than by "last write wins": `Ok` is
/// final, `Error` may replace another `Error` because the message may improve, and
/// `Unset` is what a span already has.
#derive(Eq, Debug)
pub(all) enum Status {
  Unset
  Ok
  Error(String)
}

///|
pub extend Status with Eq::{equal, not_equal}

///|
pub extend Status with Debug::{to_repr}

///|
/// The status as text, with the description beside the code that carries it.
pub impl Show for Status with fn output(self, logger) {
  match self {
    Unset => logger.write_string("Unset")
    Ok => logger.write_string("Ok")
    Error(message) => {
      logger.write_string("Error(")
      logger.write_string(message)
      logger.write_char(')')
    }
  }
}

///|
pub extend Status with Show::{to_string, output}

///|
/// One attribute value.
///
/// The arrays are separate variants rather than one array of `Value` because
/// OpenTelemetry requires an array attribute to be homogeneous, and because that is
/// what an exporter has to write: a mixed array has no single type tag.
#derive(Eq, Debug)
pub(all) enum Value {
  Bool(Bool)
  /// A signed 64-bit integer. Nanosecond timestamps and byte counts both fit; a
  /// `Double` would lose the low digits of a nanosecond clock.
  Int(Int64)
  Double(Double)
  Str(String)
  Bools(Array[Bool])
  Ints(Array[Int64])
  Doubles(Array[Double])
  Strs(Array[String])
}

///|
pub extend Value with Eq::{equal, not_equal}

///|
pub extend Value with Debug::{to_repr}

///|
/// The value as text, for a log line or a debug page: strings quoted so that an
/// empty one is visible, arrays bracketed and comma-separated.
pub impl Show for Value with fn output(self, logger) {
  match self {
    Bool(value) => logger.write_string(value.to_string())
    Int(value) => logger.write_string(value.to_string())
    Double(value) => logger.write_string(value.to_string())
    Str(value) => {
      logger.write_char('"')
      logger.write_string(value)
      logger.write_char('"')
    }
    Bools(values) =>
      logger.write_string(text_of(values.map(v => v.to_string())))
    Ints(values) => logger.write_string(text_of(values.map(v => v.to_string())))
    Doubles(values) =>
      logger.write_string(text_of(values.map(v => v.to_string())))
    Strs(values) =>
      logger.write_string(text_of(values.map(v => "\"" + v + "\"")))
  }
}

///|
pub extend Value with Show::{to_string, output}

///|
fn text_of(items : Array[String]) -> String {
  "[" + items.join(", ") + "]"
}

///|
/// Something that happened during a span: a name, when it happened, and what it
/// carried.
#derive(Eq, Debug)
pub(all) struct Event {
  name : String
  at : Int64
  attributes : Array[(String, Value)]
}

///|
pub extend Event with Eq::{equal, not_equal}

///|
pub extend Event with Debug::{to_repr}

///|
/// A causal relationship to another span that is not this one's parent.
#derive(Eq, Debug)
pub(all) struct Link {
  context : TraceContext
  attributes : Array[(String, Value)]
}

///|
pub extend Link with Eq::{equal, not_equal}

///|
pub extend Link with Debug::{to_repr}

///|
/// How much a span gave up at its limits.
#derive(Eq, Debug)
pub(all) struct Dropped {
  attributes : Int32
  events : Int32
  links : Int32
}

///|
pub extend Dropped with Eq::{equal, not_equal}

///|
pub extend Dropped with Debug::{to_repr}

///|
/// Nothing dropped, the value a span starts with.
pub let dropped_nothing : Dropped = { attributes: 0, events: 0, links: 0, }

///|
/// A finished span, as a `Sink` receives it.
#derive(Eq, Debug)
pub(all) struct SpanData {
  context : TraceContext
  parent : Bytes?
  name : String
  kind : SpanKind
  start : Int64
  end : Int64
  attributes : Array[(String, Value)]
  events : Array[Event]
  links : Array[Link]
  status : Status
  dropped : Dropped
}

///|
pub extend SpanData with Eq::{equal, not_equal}

///|
pub extend SpanData with Debug::{to_repr}

///|
/// Whether this span carries the `sampled` bit.
pub fn SpanData::sampled(self : SpanData) -> Bool {
  self.context.sampled()
}

///|
/// How long the span lasted, in nanoseconds.
pub fn SpanData::duration(self : SpanData) -> Int64 {
  self.end - self.start
}
