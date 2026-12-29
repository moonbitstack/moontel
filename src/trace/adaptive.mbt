// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Adaptive head sampler that adjusts sampling rate per operation using an EWMA
/// of observed request rates against a target spans-per-window budget.
///
/// The current threshold can also be encoded into W3C `tracestate` using the
/// OpenTelemetry `ot=th:<hex>` format so downstream hops see the decision weight.
pub struct AdaptiveSampler {
  target_per_window : Double
  min_rate : Double
  max_rate : Double
  alpha : Double
  counts : Map[String, Double]
  rates : Map[String, Double]
}

///|
pub fn AdaptiveSampler::new(
  target_per_window~ : Double = 100.0,
  min_rate~ : Double = 0.01,
  max_rate~ : Double = 1.0,
  alpha~ : Double = 0.25,
) -> AdaptiveSampler {
  let lo = clamp_unit(min_rate)
  let hi = clamp_unit(max_rate)
  let hi = if hi < lo { lo } else { hi }
  let a = if alpha <= 0.0 { 0.05 } else if alpha > 1.0 { 1.0 } else { alpha }
  {
    target_per_window: if target_per_window < 1.0 {
      1.0
    } else {
      target_per_window
    },
    min_rate: lo,
    max_rate: hi,
    alpha: a,
    counts: Map([]),
    rates: Map([]),
  }
}

///|
/// Record the end of one sampling window, updating per-operation sampling rates
/// with an exponential weighted moving average.
pub fn AdaptiveSampler::rotate(self : AdaptiveSampler) -> Unit {
  for key, observed in self.counts {
    let raw_rate = if observed <= 0.0 {
      self.max_rate
    } else {
      clamp_range(
        self.target_per_window / observed,
        self.min_rate,
        self.max_rate,
      )
    }
    let prev = self.rates.get(key).unwrap_or(self.max_rate)
    self.rates[key] = prev * (1.0 - self.alpha) + raw_rate * self.alpha
    self.counts[key] = 0.0
  }
}

///|
/// Current sampling rate for `name`.
pub fn AdaptiveSampler::rate_of(
  self : AdaptiveSampler,
  name : String,
) -> Double {
  self.rates.get(name).unwrap_or(self.max_rate)
}

///|
pub impl Sampler for AdaptiveSampler with fn should_sample(self, request) {
  let seen = self.counts.get(request.name).unwrap_or(0.0)
  self.counts[request.name] = seen + 1.0
  let rate = self.rate_of(request.name)
  if rate >= 1.0 {
    return RecordAndSample
  }
  if rate <= 0.0 {
    return Drop
  }
  let bound : Int64 = (rate * 9223372036854775808.0).to_int64()
  if sample_point(request.trace_id) < bound {
    RecordAndSample
  } else {
    Drop
  }
}

///|
pub impl Sampler for AdaptiveSampler with fn description(self) {
  "AdaptiveSampler{target=\{self.target_per_window}}"
}

///|
pub extend AdaptiveSampler with Sampler::{should_sample, description}

///|
/// Insert OpenTelemetry probabilistic threshold `ot=th:<hex>` into `state`.
/// A rate of `1.0` produces `th:0` (keep everything); smaller rates encode the
/// rejection probability scaled to 16 bits.
pub fn tracestate_with_threshold(
  state : TraceState,
  rate : Double,
) -> TraceState raise Refused {
  let r = clamp_unit(rate)
  let threshold = if r >= 1.0 {
    0
  } else if r <= 0.0 {
    65536
  } else {
    ((1.0 - r) * 65536.0).to_int()
  }
  let value = "th:" + hex16(threshold)
  state.insert(key="ot", value~)
}

///|
fn hex16(value : Int32) -> String {
  if value <= 0 {
    return "0"
  }
  let out = StringBuilder()
  let mut started = false
  let mut shift = 16
  while shift >= 0 {
    let nibble = (value >> shift) & 0x0f
    if nibble != 0 || started || shift == 0 {
      out.write_char(hex_digit(nibble))
      started = true
    }
    shift = shift - 4
  }
  out.to_string()
}

///|
fn clamp_unit(v : Double) -> Double {
  clamp_range(v, 0.0, 1.0)
}

///|
fn clamp_range(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}
