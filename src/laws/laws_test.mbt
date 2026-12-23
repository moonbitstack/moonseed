///|
test "moonseed formal laws" {
  assert_eq(@laws.clamp_entropy_len(-5), 0)
  assert_eq(@laws.clamp_entropy_len(100000), 65536)
  assert_eq(@laws.clamp_entropy_len(32), 32)
  assert_eq(@laws.remaining_entropy_budget(16, 64), 48)
  assert_true(@laws.valid_sample_bound(5, 10))
}
