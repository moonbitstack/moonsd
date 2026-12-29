// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "HoldConfig, ViewConfig, SubsetConfig follow Preset < Config < Flat" {
  let cfg_h = @view.HoldConfig::new(ttl_ms=5000, drain_ms=250)
  let resolved_h = @view.HoldConfig::resolve(config=cfg_h, drain_ms=500)
  assert_eq(resolved_h.ttl_ms, 5000)
  assert_eq(resolved_h.drain_ms, 500)
  assert_eq(resolved_h.backoff_ms, @view.hold_preset.backoff_ms)
  let cfg_v = @view.ViewConfig::new(retry_ms=200, panic_threshold=0.6)
  let resolved_v = @view.ViewConfig::resolve(config=cfg_v, only_passing=true)
  assert_eq(resolved_v.retry_ms, 200)
  assert_eq(resolved_v.panic_threshold, 0.6)
  assert_eq(resolved_v.only_passing, true)
  let resolved_s = @view.SubsetConfig::resolve(
    client_index=2,
    client_total=10,
    subset_size=4,
  )
  assert_eq(resolved_s.client_index, 2)
  assert_eq(resolved_s.client_total, 10)
  assert_eq(resolved_s.subset_size, 4)
}

///|
test "invalid config ratios and bounds raise Refused::Malformed" {
  let bad_ratio = try @view.HoldConfig::resolve(renew_ratio=0.0) catch {
    @moonsd.Refused::Malformed(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(bad_ratio)
  let bad_panic = try @view.ViewConfig::resolve(panic_threshold=1.5) catch {
    @moonsd.Refused::Malformed(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(bad_panic)
  let bad_subset = try
    @view.SubsetConfig::resolve(client_index=5, client_total=5)
  catch {
    @moonsd.Refused::Malformed(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(bad_subset)
}

///|
test "View panic_threshold retains last good snapshot and fires diff hooks" {
  let diffs : Array[@view.ViewDiff] = []
  let panics : Array[(Int32, Int32)] = []
  let view = @view.new_view(
    config=@view.ViewConfig::new(panic_threshold=0.5),
    on_diff=d => diffs.push(d),
    on_panic=(prev, next) => panics.push((prev, next)),
  )
  let e1 = @moonsd.Endpoint::new("10.0.0.1", 80, id="e1")
  let e2 = @moonsd.Endpoint::new("10.0.0.2", 80, id="e2")
  assert_true(view.apply({ endpoints: [e1, e2], revision: 1L, }))
  assert_eq(view.len(), 2)
  assert_eq(view[0], e1)
  assert_eq(view.iter().count(), 2)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].added.length(), 2)
  // Sudden drop to empty list triggers panic guard and preserves previous snapshot.
  assert_true(!view.apply({ endpoints: [], revision: 2L, }))
  assert_true(view.in_panic())
  assert_eq(view.len(), 2)
  assert_eq(view.revision(), 1L)
  assert_eq(panics, [(2, 0)])
  // Update back above threshold clears panic and reports updated diff.
  let e1_warn = @policy.set_health(e1, Warning)
  assert_true(
    @view.apply_update(
      view,
      { endpoints: [e1_warn, e2], revision: 3L, },
      config=@view.ViewConfig::new(panic_threshold=0.5, only_passing=false),
    ),
  )
  assert_true(!view.in_panic())
  assert_eq(diffs.length(), 2)
  assert_eq(diffs[1].updated.length(), 1)
}
