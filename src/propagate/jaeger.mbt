// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// CNCF Jaeger (`uber-trace-id` and `uberctx-*`) propagator.
///
/// Format: `{trace-id}:{span-id}:{parent-span-id}:{flags}` where `trace-id` is
/// 1..32 hex chars (left-padded to 32) and `span-id` is 1..16 hex chars
/// (left-padded to 16).
pub struct JaegerPropagator {}

///|
pub let jaeger_propagator : JaegerPropagator = JaegerPropagator::{ }

///|
pub impl Propagator for JaegerPropagator with fn fields(_self) {
  ["uber-trace-id"]
}

///|
pub impl Propagator for JaegerPropagator with fn extract(_self, headers) {
  let context = match find_header(headers, "uber-trace-id") {
    Some(raw) => parse_jaeger_header(raw[:])
    None => None
  }
  let mut baggage = empty_baggage
  for header in headers {
    let lower = header.0.to_lower()
    if lower.has_prefix("uberctx-") && lower.length() > 8 {
      let key = lower.exact_view(start=8, end=lower.length()).to_owned()
      baggage = baggage.add({
        key,
        value: percent_decode(header.1[:]),
        properties: [],
      })
    }
  }
  { context, baggage, }
}

///|
pub impl Propagator for JaegerPropagator with fn inject(
  _self,
  headers,
  extracted,
) {
  let out = headers.copy()
  match extracted.context {
    None => ()
    Some(ctx) => {
      let tid = @base16.encode(ctx.trace_id[:])
      let sid = @base16.encode(ctx.span_id[:])
      let flags = if ctx.sampled() { "1" } else { "0" }
      out.push(("uber-trace-id", tid + ":" + sid + ":0:" + flags))
    }
  }
  for entry in extracted.baggage.members {
    out.push(("uberctx-" + entry.key, entry.value))
  }
  out
}

///|
pub extend JaegerPropagator with Propagator::{fields, extract, inject}

///|
fn parse_jaeger_header(input : StringView) -> @trace.TraceContext? {
  let parts : Array[String] = []
  let mut start = 0
  for i in 0..<=input.length() {
    if i == input.length() || input[i] == ':' {
      parts.push(input.exact_view(start~, end=i).to_owned())
      start = i + 1
    }
  }
  if parts.length() != 4 {
    return None
  }
  let tid = left_pad_hex_id(parts[0], 32, 16)
  let sid = left_pad_hex_id(parts[1], 16, 8)
  let sampled = parts[3] == "1" || parts[3] == "01"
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

///|
fn left_pad_hex_id(raw : String, hex_len : Int32, byte_len : Int32) -> Bytes? {
  if raw.length() == 0 || raw.length() > hex_len {
    return None
  }
  let out = StringBuilder()
  let pad = hex_len - raw.length()
  for _ in 0..<pad {
    out.write_char('0')
  }
  out.write_string(raw.to_lower())
  let decoded = @base16.decode(out.to_string()[:]) catch { _ => return None }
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
