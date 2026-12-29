// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Vendor state travelling with the trace, as an ordered list of at most 32
/// list-members (W3C Trace Context §3.3.1).
///
/// It is a list, not a map: the order is what a hop writes back, the first member
/// belongs to the closest hop, and two members may not share a key. The update
/// operations return a new state rather than editing this one, so that a caller
/// holding the state that arrived cannot change what it arrived as.
#derive(Eq, Debug)
pub(all) struct TraceState {
  members : Array[(String, String)]
}

///|
pub extend TraceState with Eq::{equal, not_equal}

///|
pub extend TraceState with Debug::{to_repr}

///|
/// No vendor state: what a new trace starts with, and what a hop that carries
/// nothing forward hands on.
pub let empty_trace_state : TraceState = { members: [], }

///|
/// The list-members W3C Trace Context allows in one `tracestate` (§3.3.1).
pub let tracestate_limit : Int32 = 32

///|
/// How many list-members the state carries.
pub fn TraceState::len(self : TraceState) -> Int32 {
  self.members.length()
}

///|
/// Whether the hop carried no vendor state at all.
pub fn TraceState::is_empty(self : TraceState) -> Bool {
  self.members.is_empty()
}

///|
/// The value `key` is bound to, or `None` when the state has no such member.
pub fn TraceState::get(self : TraceState, key : String) -> String? {
  for entry in self.members {
    if entry.0 == key {
      return Some(entry.1)
    }
  }
  None
}

///|
/// The header value: members in order, `key=value`, comma-separated, with no
/// whitespace (W3C Trace Context §3.3.1.2). Empty when there is no state, which on
/// the wire is the same as no header being sent.
pub fn TraceState::to_header(self : TraceState) -> String {
  let out = StringBuilder()
  for i, entry in self.members {
    if i > 0 {
      out.write_char(',')
    }
    out.write_string(entry.0)
    out.write_char('=')
    out.write_string(entry.1)
  }
  out.to_string()
}

///|
/// Parse a `tracestate` header value.
///
/// Strict on purpose: a list-member that does not match the grammar or a list
/// longer than 32 members refuses the whole header.
///
/// Whitespace before a member and after a value is dropped, as is whitespace
/// around the commas; whitespace anywhere else is part of a key or a value that
/// the grammar does not allow.
pub fn TraceState::parse(input : StringView) -> TraceState raise Refused {
  let members : Array[(String, String)] = []
  if input.length() == 0 {
    return { members, }
  }
  let n = input.length()
  let mut start = 0
  let mut i = 0
  while i <= n {
    if i == n || input[i].to_int() == 0x2c {
      let (lo, hi) = trim(input, start, i)
      if lo < hi {
        let ((key_lo, key_hi), (value_lo, value_hi)) = split_member(
          input, lo, hi,
        )
        check_key(input, key_lo, key_hi)
        check_value(input, value_lo, value_hi)
        let key = input.exact_view(start=key_lo, end=key_hi).to_owned()
        if !members.any(entry => entry.0 == key) {
          members.push(
            (key, input.exact_view(start=value_lo, end=value_hi).to_owned()),
          )
        }
        if members.length() > tracestate_limit {
          raise Refused::TooMany(limit=tracestate_limit, got=members.length())
        }
      }
      start = i + 1
    }
    i = i + 1
  }
  { members, }
}

///|
/// The same state with `key` set to `value` as the member closest to this hop
/// (W3C Trace Context §3.3.1): an existing member with that key is replaced rather
/// than moved, and a list already at 32 members drops its rightmost.
pub fn TraceState::insert(
  self : TraceState,
  key~ : String,
  value~ : String,
) -> TraceState raise Refused {
  check_key(key[:], 0, key.length())
  check_value(value[:], 0, value.length())
  let members : Array[(String, String)] = [(key, value)]
  for entry in self.members {
    if entry.0 != key {
      members.push(entry)
    }
  }
  while members.length() > tracestate_limit {
    members.pop() |> ignore
  }
  { members, }
}

///|
/// The same state without the member `key` names, and unchanged when there is
/// none.
pub fn TraceState::delete(self : TraceState, key : String) -> TraceState {
  { members: self.members.filter(entry => entry.0 != key), }
}

// ------------------------------------------------------------------ internals

///|
/// The bounds of `s[start..<end]` with leading and trailing OWS removed.
fn trim(s : StringView, start : Int32, end : Int32) -> (Int32, Int32) {
  let mut lo = start
  let mut hi = end
  while lo < hi && is_ows(s[lo].to_int()) {
    lo = lo + 1
  }
  while hi > lo && is_ows(s[hi - 1].to_int()) {
    hi = hi - 1
  }
  (lo, hi)
}

///|
fn is_ows(c : Int32) -> Bool {
  c == 0x20 || c == 0x09
}

///|
/// Split one list-member at its first `=` (W3C Trace Context §3.3.1).
fn split_member(
  s : StringView,
  start : Int32,
  end : Int32,
) -> ((Int32, Int32), (Int32, Int32)) raise Refused {
  let mut i = start
  while i < end {
    if s[i].to_int() == 0x3d {
      return ((start, i), (i + 1, end))
    }
    i = i + 1
  }
  raise Refused::Field(at=start, want="key=value")
}

///|
/// A tracestate key, over `s[start..<end]`, following W3C reference parser rules.
fn check_key(s : StringView, start : Int32, end : Int32) -> Unit raise Refused {
  if start == end {
    raise Refused::Field(at=start, want="a tracestate key")
  }
  if end - start > 256 {
    raise Refused::TooLong(limit=256, got=end - start)
  }
  let first = s[start].to_int()
  if !(is_lcalpha(first) || is_digit(first)) {
    raise Refused::Field(
      at=start,
      want="a key that starts with a lowercase letter or a digit",
    )
  }
  let mut i = start + 1
  while i < end {
    let c = s[i].to_int()
    if !(is_lcalpha(c) ||
      is_digit(c) ||
      c == 0x5f ||
      c == 0x2d ||
      c == 0x2a ||
      c == 0x2f ||
      c == 0x40) {
      raise Refused::Field(at=i, want="a key character")
    }
    i = i + 1
  }
}

///|
/// W3C Trace Context §3.3.1.1 `value`: up to 256 characters from
/// `%x20-2B / %x2D-3C / %x3E-7E`, and the last one may not be a space.
fn check_value(
  s : StringView,
  start : Int32,
  end : Int32,
) -> Unit raise Refused {
  if start == end {
    raise Refused::Field(at=start, want="a tracestate value")
  }
  if end - start > 256 {
    raise Refused::TooLong(limit=256, got=end - start)
  }
  let mut i = start
  while i < end {
    let c = s[i].to_int()
    if c < 0x20 || c > 0x7e || c == 0x2c || c == 0x3d {
      raise Refused::Field(at=i, want="a tracestate value character")
    }
    i = i + 1
  }
  if s[end - 1].to_int() == 0x20 {
    raise Refused::Field(
      at=end - 1,
      want="a value that does not end in a space",
    )
  }
}

///|
fn is_lcalpha(c : Int32) -> Bool {
  c >= 0x61 && c <= 0x7a
}

///|
fn is_digit(c : Int32) -> Bool {
  c >= 0x30 && c <= 0x39
}
