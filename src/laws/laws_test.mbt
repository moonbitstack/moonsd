///|
test "moonsd formal laws" {
  assert_eq(@laws.clamp_ttl(0), 1)
  assert_eq(@laws.clamp_ttl(9999999), 3600000)
  assert_eq(@laws.clamp_ttl(15000), 15000)
  assert_eq(@laws.renew_interval(15000), 5000)
  assert_eq(@laws.renew_interval(2), 1)
  assert_eq(@laws.next_revision(10), 11)
  assert_true(@laws.renew_within_ttl(15000))
  assert_true(@laws.renew_within_ttl(1))
}
