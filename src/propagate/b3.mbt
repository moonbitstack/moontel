// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Zipkin B3 single-header (`b3`) and multi-header (`X-B3-*`) propagator.
///
/// Supports both 64-bit (left-padded with 16 zero hex chars) and 128-bit trace
/// identifiers so legacy B3 callers interoperate cleanly with W3C Trace Context.
pub struct B3Propagator {
  single : Bool
}

///|
pub let b3_propagator : B3Propagator = { single: false, }

///|
pub let b3_single_propagator : B3Propagator = { single: true, }

///|
pub fn B3Propagator::new(single~ : Bool = false) -> B3Propagator {
  { single, }
}

///|
pub impl Propagator for B3Propagator with fn fields(self) {
  if self.single {
    ["b3"]
  } else {
    ["x-b3-traceid", "x-b3-spanid", "x-b3-sampled"]
  }
}

///|
pub impl Propagator for B3Propagator with fn extract(_self, headers) {
  let context = match find_header(headers, "b3") {
    Some(value) => parse_b3_single(value[:])
    None => parse_b3_multi(headers)
  }
  { context, baggage: empty_baggage, }
}

///|
pub impl Propagator for B3Propagator with fn inject(self, headers, extracted) {
  match extracted.context {
    None => headers
    Some(ctx) => {
      let tid = @base16.encode(ctx.trace_id[:])
      let sid = @base16.encode(ctx.span_id[:])
      let sampled = if ctx.sampled() { "1" } else { "0" }
      let out = headers.copy()
      if self.single {
        out.push(("b3", tid + "-" + sid + "-" + sampled))
      } else {
        out.push(("X-B3-TraceId", tid))
        out.push(("X-B3-SpanId", sid))
        out.push(("X-B3-Sampled", sampled))
      }
      out
    }
  }
}

///|
pub extend B3Propagator with Propagator::{fields, extract, inject}

///|
/// Parse Zipkin B3 single header: `{TraceId}-{SpanId}[-{SamplingState}[-{ParentSpanId}]]`.
fn parse_b3_single(input : StringView) -> @trace.TraceContext? {
  let parts : Array[String] = []
  let mut start = 0
  for i in 0..<=input.length() {
    if i == input.length() || input[i] == '-' {
      parts.push(input.exact_view(start~, end=i).to_owned())
      start = i + 1
    }
  }
  if parts.length() < 2 {
    return None
  }
  let trace_id = decode_hex_id(parts[0][:], 16, allow_half=true)
  let span_id = decode_hex_id(parts[1][:], 8, allow_half=false)
  let sampled = if parts.length() >= 3 {
    parts[2] == "1" || parts[2] == "d"
  } else {
    false
  }
  match (trace_id, span_id) {
    (Some(tid), Some(sid)) =>
      Some(
        @trace.TraceContext::new(
          trace_id=tid,
          span_id=sid,
          flags=if sampled { @trace.sampled_flag } else { b'\x00' },
          remote=true,
        ),
      )
    _ => None
  }
}

///|
/// Parse Zipkin B3 multi-header form (`X-B3-TraceId`, `X-B3-SpanId`, `X-B3-Sampled`).
fn parse_b3_multi(headers : Array[(String, String)]) -> @trace.TraceContext? {
  let tid_raw = find_header(headers, "x-b3-traceid")
  let sid_raw = find_header(headers, "x-b3-spanid")
  match (tid_raw, sid_raw) {
    (Some(tid_s), Some(sid_s)) => {
      let tid = decode_hex_id(tid_s[:], 16, allow_half=true)
      let sid = decode_hex_id(sid_s[:], 8, allow_half=false)
      let sampled = match find_header(headers, "x-b3-sampled") {
        Some("1") | Some("true") => true
        _ => find_header(headers, "x-b3-flags") == Some("1")
      }
      match (tid, sid) {
        (Some(trace_id), Some(span_id)) =>
          Some(
            @trace.TraceContext::new(
              trace_id~,
              span_id~,
              flags=if sampled { @trace.sampled_flag } else { b'\x00' },
              remote=true,
            ),
          )
        _ => None
      }
    }
    _ => None
  }
}

///|
fn find_header(headers : Array[(String, String)], name : String) -> String? {
  let want = name.to_lower()
  for header in headers {
    if header.0.to_lower() == want {
      return Some(header.1)
    }
  }
  None
}

///|
fn decode_hex_id(
  hex : StringView,
  byte_len : Int32,
  allow_half~ : Bool,
) -> Bytes? {
  let want = byte_len * 2
  let padded = if allow_half && hex.length() == byte_len {
    "0000000000000000" + hex.to_owned()
  } else if hex.length() == want {
    hex.to_owned()
  } else {
    return None
  }
  let lowered = padded.to_lower()
  let decoded = @base16.decode(lowered[:]) catch { _ => return None }
  if decoded.length() != byte_len {
    return None
  }
  let mut non_zero = false
  for i in 0..<byte_len {
    if decoded[i] != b'\x00' {
      non_zero = true
      break
    }
  }
  if non_zero {
    Some(decoded)
  } else {
    None
  }
}
