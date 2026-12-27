///|
test "moonseed formal laws" {
  assert_eq(@laws.clamp_entropy_len(-5), 0)
  assert_eq(@laws.clamp_entropy_len(100000), 65536)
  assert_eq(@laws.clamp_entropy_len(32), 32)
  assert_eq(@laws.remaining_entropy_budget(16, 64), 48)
  assert_true(@laws.valid_sample_bound(5, 10))
  assert_true(@laws.law_rct_cutoff_monotone(20, 1, 8))
  assert_true(@laws.law_below_mask_covers_bound(5))
  assert_true(@laws.law_replay_atomic_cursor(16, 4, 8))
  assert_true(@laws.law_replay_atomic_cursor(16, 12, 8))
}
