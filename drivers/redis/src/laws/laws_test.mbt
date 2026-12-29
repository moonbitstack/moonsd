///|
test "laws sanity checks" {
  assert_eq(@laws.slot_in_bounds(0), 0)
  assert_eq(@laws.slot_in_bounds(16384), 0)
  assert_eq(@laws.slot_in_bounds(65535), 16383)
  assert_eq(@laws.empty_tag_fallback(0, 1), 0)
  assert_eq(@laws.empty_tag_fallback(0, 2), 1)
  assert_true(@laws.leftmost_tag_valid(1, 5, 10))
  assert_eq(@laws.frame_quota_step(100, 30), 70)
  assert_eq(@laws.frame_quota_step(100, 150), 0)
  assert_true(@laws.slot_ranges_disjoint(0, 5460, 5461, 10922, 5460))
  assert_true(@laws.slot_ranges_cover_all(8191, 8192))
  assert_eq(@laws.redirect_step(3), 2)
  assert_eq(@laws.backoff_delay_capped(5000, 2000), 2000)
  assert_eq(@laws.backoff_delay_capped(-10, 2000), 0)
}
