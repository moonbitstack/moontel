// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "ring spool enforces capacity and fifo order" {
  let spool = RingSpool::new(capacity=2)
  assert_true(spool.push(b"a"))
  assert_true(spool.push(b"b"))
  assert_true(!spool.push(b"c"))
  assert_eq(spool.len(), 2)
  assert_eq(spool.dropped(), 1L)
  assert_eq(spool.pop(), Some(b"a"))
  assert_eq(spool.pop(), Some(b"b"))
  assert_eq(spool.pop(), None)
}
