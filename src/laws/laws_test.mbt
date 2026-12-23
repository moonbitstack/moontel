///|
test "moontel formal laws" {
  assert_eq(@laws.clamp_sample_permille(-1), 0)
  assert_eq(@laws.clamp_sample_permille(20000), 10000)
  assert_eq(@laws.clamp_sample_permille(2500), 2500)
  assert_true(@laws.should_sample(100, 2500))
  assert_false(@laws.should_sample(3000, 2500))
  assert_eq(@laws.clamp_attr_count(50, 128), 50)
  assert_eq(@laws.clamp_attr_count(200, 128), 128)
  assert_true(@laws.full_rate_always_samples(0, 10000))
  assert_true(@laws.full_rate_always_samples(9999, 10000))
}
