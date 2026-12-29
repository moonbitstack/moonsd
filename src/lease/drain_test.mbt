// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
async test "LeaseHold marks draining as Maintenance weight 0 before deregister" {
  let reg = @memory.Registry::new()
  let ep = @moonsd.Endpoint::new("10.0.0.1", 8080, id="svc-1", weight=10)
  let hold = @lease.LeaseHold::acquire(reg, "api", ep, ttl=5000)
  assert_true(!hold.is_draining())
  assert_eq(reg.resolve("api").length(), 1)
  hold.mark_draining(drain_ms=5)
  assert_true(hold.is_draining())
  let draining = reg.resolve("api")
  assert_eq(draining.length(), 1)
  assert_eq(draining[0].weight, 0)
  assert_eq(@policy.health_of(draining[0]), @policy.HealthState::Maintenance)
  hold.deregister()
  assert_eq(reg.resolve("api").length(), 0)
}

///|
async test "with_lease drains and deregisters on exit" {
  let reg = @memory.Registry::new()
  let ep = @moonsd.Endpoint::new("10.0.0.2", 8080, id="svc-2", weight=5)
  let out = @lease.with_lease(reg, "api", ep, drain_ms=5, h => {
    assert_true(!h.is_draining())
    assert_eq(reg.resolve("api").length(), 1)
    42
  })
  assert_eq(out, 42)
  assert_eq(reg.resolve("api").length(), 0)
}

///|
test "renew_after_ratio clamps safely" {
  assert_eq(@lease.renew_after_ratio(9000, 1.0 / 3.0), 3000)
  assert_eq(@lease.renew_after_ratio(1, 0.1), 1)
  assert_eq(@lease.renew_after_ratio(1000, 2.0), 1000)
}
