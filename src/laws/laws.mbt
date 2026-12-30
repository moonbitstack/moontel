// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// 1. Sampling permille clamping stays inside `[0, 10000]`.
pub fn clamp_sample_permille(
  rate : Int32,
) -> Int32 where {
  proof_ensure: r => valid_sample_permille(r),
} {
  if rate < 0 {
    0
  } else if rate > 10000 {
    10000
  } else {
    rate
  }
}

///|
/// 2. Deterministic bucket sampling predicate.
#proof_pure
pub fn should_sample(bucket : Int32, rate_permille : Int32) -> Bool {
  bucket >= 0 && bucket < rate_permille
}

///|
/// 3. Attribute count clamping never exceeds `limit` and stays non-negative.
pub fn clamp_attr_count(
  count : Int32,
  limit : Int32,
) -> Int32 where {
  proof_require: count >= 0 && limit >= 0,
  proof_ensure: r => r >= 0 && r <= limit,
} {
  if count > limit {
    limit
  } else {
    count
  }
}

///|
/// 4. Full rate (10000 permille) always samples every valid bucket.
pub fn full_rate_always_samples(
  bucket : Int32,
  rate_permille : Int32,
) -> Bool where {
  proof_require: bucket >= 0 && bucket < 10000 && rate_permille == 10000,
  proof_ensure: r => r,
} {
  bucket >= 0 && bucket < rate_permille
}

///|
/// 5. Zero rate (0 permille) never samples any bucket.
pub fn zero_rate_never_samples(
  bucket : Int32,
) -> Bool where {
  proof_require: bucket >= 0 && bucket < 10000,
  proof_ensure: r => !r,
} {
  bucket >= 0 && bucket < 0
}

///|
/// 6. Five-row ParentBased decision completeness:
/// `has_parent` selects one of the four `(remote, sampled)` delegate flags,
/// otherwise returns `root_sample`.
pub fn parent_based_decision(
  has_parent : Bool,
  parent_remote : Bool,
  parent_sampled : Bool,
  root_sample : Bool,
  remote_sampled : Bool,
  remote_unsampled : Bool,
  local_sampled : Bool,
  local_unsampled : Bool,
) -> Bool where {
  proof_ensure: r => {
    (has_parent || r == root_sample) &&
    (!(has_parent && parent_remote && parent_sampled) || r == remote_sampled) &&
    (!(has_parent && parent_remote && !parent_sampled) || r == remote_unsampled) &&
    (!(has_parent && !parent_remote && parent_sampled) || r == local_sampled) &&
    (!(has_parent && !parent_remote && !parent_sampled) || r == local_unsampled)
  },
} {
  if !has_parent {
    root_sample
  } else if parent_remote {
    if parent_sampled {
      remote_sampled
    } else {
      remote_unsampled
    }
  } else if parent_sampled {
    local_sampled
  } else {
    local_unsampled
  }
}

///|
/// 7. W3C TraceState member list never exceeds 32 entries.
pub fn clamp_tracestate_len(
  len : Int32,
) -> Int32 where {
  proof_require: len >= 0,
  proof_ensure: r => r >= 0 && r <= 32,
} {
  if len > 32 {
    32
  } else {
    len
  }
}

///|
/// 8. W3C Baggage header byte size never exceeds 8192 bytes.
pub fn clamp_baggage_bytes(
  size : Int32,
) -> Int32 where {
  proof_require: size >= 0,
  proof_ensure: r => r >= 0 && r <= 8192,
} {
  if size > 8192 {
    8192
  } else {
    size
  }
}

///|
/// 9. Batch queue conservation: `pushed == len + taken + dropped`.
pub fn batch_conservation(
  queued : Int32,
  taken : Int32,
  dropped : Int32,
  pushed : Int32,
) -> Bool where {
  proof_require: queued >= 0 &&
  taken >= 0 &&
  dropped >= 0 &&
  pushed >= 0 &&
  queued + taken + dropped == pushed,
  proof_ensure: r => r,
} {
  queued + taken + dropped == pushed
}

///|
/// 10. TailSampler ring buffer occupancy never exceeds `max_traces`.
pub fn tail_buffer_bound(
  active : Int32,
  max_traces : Int32,
) -> Int32 where {
  proof_require: active >= 0 && max_traces >= 1,
  proof_ensure: r => r >= 0 && r <= max_traces,
} {
  if active >= max_traces {
    max_traces
  } else {
    active
  }
}

///|
/// 11. W3C Baggage member count never exceeds 180 entries.
pub fn clamp_baggage_members(
  count : Int32,
) -> Int32 where {
  proof_require: count >= 0,
  proof_ensure: r => r >= 0 && r <= 180,
} {
  if count > 180 {
    180
  } else {
    count
  }
}

///|
/// 12. Exponential histogram scale downshift stays within `[-10, 20]` and is monotonic non-increasing.
pub fn downshift_exp_scale(
  scale : Int32,
  delta : Int32,
) -> Int32 where {
  proof_require: scale >= -10 && scale <= 20 && delta >= 0 && delta <= 30,
  proof_ensure: r => r >= -10 && r <= 20 && r <= scale,
} {
  let next = scale - delta
  if next < -10 {
    -10
  } else {
    next
  }
}

///|
/// 13. Metric span duration is non-negative when `end_tick >= start_tick`.
pub fn span_duration_nonneg(
  start_tick : Int32,
  end_tick : Int32,
) -> Int32 where {
  proof_require: start_tick >= 0 && end_tick >= start_tick,
  proof_ensure: r => r >= 0 && start_tick + r == end_tick,
} {
  end_tick - start_tick
}
