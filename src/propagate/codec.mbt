// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Percent-decode a value (RFC 3986 §2.1), leaving UTF-8 intact.
fn percent_decode(text : StringView) -> String {
  @moonurl.unescape_text(text)
}

///|
/// Percent-encode a value for the wire: every octet outside `baggage-octet`, and
/// `%` itself, in uppercase hexadecimal. Spaces become `%20`, never `+`.
fn encode_value(value : String, out : StringBuilder) -> Unit {
  let raw = @utf8.encode(value)
  for byte in raw {
    let c = byte.to_int()
    if is_baggage_octet(c) && c != 0x25 {
      out.write_char(c.unsafe_to_char())
    } else {
      out.write_char('%')
      out.write_char(hex_char(c >> 4))
      out.write_char(hex_char(c & 0x0f))
    }
  }
}

///|
fn hex_char(value : Int32) -> Char {
  if value < 10 {
    (0x30 + value).unsafe_to_char()
  } else {
    (0x41 + value - 10).unsafe_to_char()
  }
}
