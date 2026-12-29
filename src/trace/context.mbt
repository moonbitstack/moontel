// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Why a header, an id or a span id source was refused.
///
/// One error type for the whole module: a caller parsing an inbound
/// `traceparent` and a caller handing the tracer a broken source of randomness
/// both have one thing to catch.
#derive(Eq, Debug)
pub(all) suberror Refused {
  /// A field that is not what the grammar asks for, at this offset in the input.
  Field(at~ : Int32, want~ : String)
  /// A character that has to be a lowercase hexadecimal digit and is not, at
  /// this offset. Uppercase is refused here because W3C Trace Context writes the
  /// fields in lowercase, and a parser that accepted both would let two spellings
  /// of one trace id into the same backend.
  NotHex(at~ : Int32)
  /// An id that is all zero octets, which W3C Trace Context declares invalid.
  Zero(at~ : Int32)
  /// More list-members than the limit allows.
  TooMany(limit~ : Int32, got~ : Int32)
  /// A header longer than the limit, in octets.
  TooLong(limit~ : Int32, got~ : Int32)
  /// A source of randomness that did not hand back the number of octets asked
  /// for: `rand(16)` owes sixteen, and anything else is a broken generator rather
  /// than an id this library can guess at.
  Ids(want~ : Int32, got~ : Int32)
}

///|
pub extend Refused with Eq::{equal, not_equal}

///|
pub extend Refused with Debug::{to_repr}

///|
/// The `sampled` bit of `traceparent`'s flags field (W3C Trace Context §3.2.2.5).
pub let sampled_flag : Byte = b'\x01'

///|
/// The `random` bit W3C Trace Context level 2 uses to say a trace id was drawn
/// at random. Carried through a hop unchanged; this library does not read it.
pub let random_flag : Byte = b'\x02'

///|
/// The identity of a span: the trace it belongs to, its own id, the flags
/// travelling with it, and the vendor state riding along.
///
/// Ids are octets, not text: sixteen for the trace and eight for the span, as
/// W3C Trace Context lays them out. Hexadecimal is a spelling used at the wire
/// and in logs, and it is produced there rather than stored here.
///
/// `remote` is the specification's `IsRemote`: true for a context read off the
/// wire, false for one this process minted. It does not travel in any header.
#derive(Eq, Debug)
pub(all) struct TraceContext {
  trace_id : Bytes
  span_id : Bytes
  flags : Byte
  state : TraceState
  remote : Bool
}

///|
pub extend TraceContext with Eq::{equal, not_equal}

///|
pub extend TraceContext with Debug::{to_repr}

///|
/// Build a context from ids the caller already has. Nothing is validated: this is
/// the shape a tracer mints and a sink reads, and a caller holding a `Span`
/// already has a valid one. A context read off the wire comes from `parse`
/// instead, which does validate.
pub fn TraceContext::new(
  trace_id~ : Bytes,
  span_id~ : Bytes,
  flags~ : Byte = b'\x00',
  state~ : TraceState = empty_trace_state,
  remote~ : Bool = false,
) -> TraceContext {
  { trace_id, span_id, flags, state, remote, }
}

///|
/// Whether the trace id is sixteen octets and the span id eight, neither all
/// zero. A context that fails this is not a trace to join.
pub fn TraceContext::is_valid(self : TraceContext) -> Bool {
  is_id(self.trace_id, 16) && is_id(self.span_id, 8)
}

///|
/// Whether the `sampled` bit is set: the flag that says this span, and the
/// children that carry it, are wanted by whoever reads the traces.
pub fn TraceContext::sampled(self : TraceContext) -> Bool {
  (self.flags & sampled_flag) != b'\x00'
}

///|
/// The same context with the `sampled` bit set or cleared, which is what a
/// sampler's decision turns into. Every other flag travels as it came: a version
/// of the header this library has not met may have put meaning in them.
pub fn TraceContext::with_sampled(
  self : TraceContext,
  sampled~ : Bool,
) -> TraceContext {
  {
    ..self,
    flags: if sampled {
      self.flags | sampled_flag
    } else {
      self.flags & b'\xfe'
    },
  }
}

///|
/// The `traceparent` header value for this context: version `00`, the trace id,
/// the span id, and the flags, in lowercase hexadecimal.
pub fn TraceContext::to_traceparent(self : TraceContext) -> String {
  let out = StringBuilder()
  out.write_string("00-")
  out.write_string(@base16.encode(self.trace_id[:]))
  out.write_char('-')
  out.write_string(@base16.encode(self.span_id[:]))
  out.write_char('-')
  let flags = self.flags.to_int()
  out.write_char(hex_digit(flags >> 4))
  out.write_char(hex_digit(flags & 0x0f))
  out.to_string()
}

///|
/// Whether `bytes` is exactly `width` octets and not all zero, the shape both
/// W3C Trace Context and OpenTelemetry demand of an id.
fn is_id(bytes : Bytes, width : Int32) -> Bool {
  if bytes.length() != width {
    return false
  }
  for i in 0..<width {
    if bytes[i] != b'\x00' {
      return true
    }
  }
  false
}

///|
/// One lowercase hexadecimal digit, for the two-nibble fields the header writes
/// itself rather than handing to the base16 encoder.
fn hex_digit(value : Int32) -> Char {
  if value < 10 {
    (0x30 + value).unsafe_to_char()
  } else {
    (0x61 + value - 10).unsafe_to_char()
  }
}
