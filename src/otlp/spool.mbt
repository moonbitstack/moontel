// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Pluggable bounded queue for encoded OTLP request batches when a collector is
/// temporarily unreachable. Backends may implement this over disk WAL or VFS;
/// `RingSpool` provides a bounded in-memory ring.
pub(open) trait Spool {
  /// Append an encoded request body. Returns `false` if dropped due to bounds.
  fn push(Self, Bytes) -> Bool
  /// Pop the oldest queued body, or `None` when empty.
  fn pop(Self) -> Bytes?
  /// Number of queued bodies currently stored.
  fn len(Self) -> Int32
  /// Maximum number of bodies the spool holds.
  fn capacity(Self) -> Int32
  /// Total number of bodies dropped or evicted since creation.
  fn dropped(Self) -> Int64
}

///|
/// Bounded in-memory FIFO ring implementing `Spool`.
pub struct RingSpool {
  cap : Int32
  items : Array[Bytes]
  drops : Ref[Int64]
}

///|
pub fn RingSpool::new(capacity~ : Int32 = 128) -> RingSpool {
  { cap: if capacity < 1 { 1 } else { capacity }, items: [], drops: Ref(0L), }
}

///|
pub impl Spool for RingSpool with fn push(self, body) {
  if self.items.length() >= self.cap {
    self.drops.val = self.drops.val + 1L
    return false
  }
  self.items.push(body)
  true
}

///|
pub impl Spool for RingSpool with fn pop(self) {
  if self.items.is_empty() {
    None
  } else {
    Some(self.items.remove(0))
  }
}

///|
pub impl Spool for RingSpool with fn len(self) {
  self.items.length()
}

///|
pub impl Spool for RingSpool with fn capacity(self) {
  self.cap
}

///|
pub impl Spool for RingSpool with fn dropped(self) {
  self.drops.val
}

///|
pub extend RingSpool with Spool::{push, pop, len, capacity, dropped}
