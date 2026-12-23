///|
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
#proof_pure
pub fn should_sample(bucket : Int32, rate_permille : Int32) -> Bool {
  bucket >= 0 && bucket < rate_permille
}

///|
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
pub fn full_rate_always_samples(
  bucket : Int32,
  rate_permille : Int32,
) -> Bool where {
  proof_require: bucket >= 0 && bucket < 10000 && rate_permille == 10000,
  proof_ensure: r => r == true,
} {
  should_sample(bucket, rate_permille)
}
