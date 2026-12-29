// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "HealthState forms a bounded meet-semilattice" {
  let states : Array[@policy.HealthState] = [
    Passing,
    Warning,
    Maintenance,
    Critical,
  ]
  for a in states {
    assert_eq(a.meet(a), a)
    assert_eq(a.join(a), a)
    assert_eq(a.meet(Passing), a)
    assert_eq(a.meet(Critical), Critical)
    assert_eq(a.join(Critical), a)
    assert_eq(a.join(Passing), Passing)
    for b in states {
      assert_eq(a.meet(b), b.meet(a))
      assert_eq(a.join(b), b.join(a))
      for c in states {
        assert_eq(a.meet(b).meet(c), a.meet(b.meet(c)))
        assert_eq(a.join(b).join(c), a.join(b.join(c)))
      }
    }
  }
  assert_eq(@policy.aggregate_health([Passing, Warning]), Warning)
  assert_eq(@policy.aggregate_health([Passing, Critical, Warning]), Critical)
  assert_eq(@policy.aggregate_health([]), Passing)
}

///|
test "effective_weight scales warning and zeroes maintenance/critical" {
  let ep = @moonsd.Endpoint::new("10.0.0.1", 8080, weight=10)
  assert_eq(@policy.effective_weight(ep), 10)
  assert_eq(@policy.effective_weight(@policy.set_health(ep, Warning)), 5)
  assert_eq(
    @policy.effective_weight(@policy.set_health(ep, Warning), warning_scale=0.2),
    2,
  )
  assert_eq(@policy.effective_weight(@policy.set_health(ep, Maintenance)), 0)
  assert_eq(@policy.effective_weight(@policy.set_health(ep, Critical)), 0)
  let tiny = @policy.set_health(
    @moonsd.Endpoint::new("10.0.0.2", 8080, weight=1),
    Warning,
  )
  assert_eq(@policy.effective_weight(tiny, warning_scale=0.5), 1)
}

///|
test "route_locality prefers same zone then cascades to region and global" {
  let a = @policy.with_locality(
    @moonsd.Endpoint::new("10.0.0.1", 80, id="a", weight=5),
    @policy.Locality::new(region="r1", zone="z1"),
  )
  let b = @policy.with_locality(
    @moonsd.Endpoint::new("10.0.0.2", 80, id="b", weight=5),
    @policy.Locality::new(region="r1", zone="z2"),
  )
  let c = @policy.with_locality(
    @moonsd.Endpoint::new("10.0.0.3", 80, id="c", weight=5),
    @policy.Locality::new(region="r2", zone="z1"),
  )
  let home = @policy.Locality::new(region="r1", zone="z1")
  let same_zone = @policy.route_locality([a, b, c], home~, min_healthy_weight=4)
  assert_eq(same_zone.map(e => e.id), ["a"])
  let same_region = @policy.route_locality(
    [a, b, c],
    home~,
    min_healthy_weight=8,
  )
  assert_eq(same_region.map(e => e.id), ["a", "b"])
  let global = @policy.route_locality([a, b, c], home~, min_healthy_weight=12)
  assert_eq(global.map(e => e.id), ["a", "b", "c"])
  // Critical endpoints are excluded before locality tiers are tallied.
  let a_dead = @policy.set_health(a, Critical)
  let fallback = @policy.route_locality(
    [a_dead, b, c],
    home~,
    min_healthy_weight=4,
  )
  assert_eq(fallback.map(e => e.id), ["b"])
}

///|
test "Selector filters by labels, required keys, and min semver" {
  let e1 = @moonsd.Endpoint::new(
    "10.0.0.1",
    80,
    id="v1",
    metadata=Map([("env", "prod"), ("tier", "web"), ("version", "1.2.0")]),
  )
  let e2 = @moonsd.Endpoint::new(
    "10.0.0.2",
    80,
    id="v2",
    metadata=Map([("env", "prod"), ("tier", "web"), ("version", "1.10.0")]),
  )
  let e3 = @moonsd.Endpoint::new(
    "10.0.0.3",
    80,
    id="canary",
    metadata=Map([("env", "stage"), ("version", "2.0.0")]),
  )
  let sel = @policy.Selector::new(
    labels=Map([("env", "prod")]),
    required_keys=["tier"],
    min_version="1.9.0",
  )
  assert_eq(sel.filter([e1, e2, e3]).map(e => e.id), ["v2"])
}

///|
test "subset_aperture spreads 100 clients across 50 backends with range <= 1" {
  let backends : Array[@moonsd.Endpoint] = []
  for i in 0..<50 {
    let tag = if i < 10 { "0\{i}" } else { "\{i}" }
    backends.push(@moonsd.Endpoint::new("10.0.0.\{i}", 8080, id="b-\{tag}"))
  }
  let counts : Map[String, Int32] = Map([])
  for ep in backends {
    counts[ep.id] = 0
  }
  for c in 0..<100 {
    let picked = @policy.subset_aperture(
      backends,
      client_index=c,
      client_total=100,
      subset_size=10,
    )
    assert_eq(picked.length(), 10)
    for ep in picked {
      counts[ep.id] = counts.get(ep.id).unwrap_or(0) + 1
    }
  }
  let mut min_c = 100000
  let mut max_c = 0
  for _, v in counts {
    if v < min_c {
      min_c = v
    }
    if v > max_c {
      max_c = v
    }
  }
  assert_true(max_c - min_c <= 1)
  assert_eq(min_c, 20)
  assert_eq(max_c, 20)
}

///|
test "subset_consistent returns exact cardinality and deduplicates" {
  let backends : Array[@moonsd.Endpoint] = []
  for i in 0..<10 {
    backends.push(@moonsd.Endpoint::new("10.0.0.\{i}", 8080, id="n\{i}"))
  }
  let sub = @policy.subset_consistent(
    backends,
    client_key="client-a",
    subset_size=4,
  )
  assert_eq(sub.length(), 4)
  assert_eq(@policy.sort_unique(sub).length(), 4)
  assert_eq(
    @policy.subset_consistent(backends, client_key="client-a", subset_size=4),
    sub,
  )
  assert_eq(
    @policy.subset_consistent(backends, client_key="client-a", subset_size=99).length(),
    10,
  )
}

///|
test "endpoints_of_srv selects lowest priority and attaches TXT metadata" {
  let records : Array[@policy.SrvRecord] = [
    @policy.SrvRecord::new("b.svc.local.", 9091, priority=10, weight=5),
    @policy.SrvRecord::new("a.svc.local.", 9090, priority=10, weight=2),
    @policy.SrvRecord::new("backup.svc.local.", 9092, priority=20, weight=10),
    @policy.SrvRecord::new(".", 0, priority=1, weight=0),
  ]
  let eps = @policy.endpoints_of_srv(records, txt_meta=["region=us-1", "tls"])
  assert_eq(eps.length(), 2)
  assert_eq(eps[0].host, "a.svc.local")
  assert_eq(eps[0].port, 9090)
  assert_eq(eps[0].weight, 2)
  assert_eq(eps[0].metadata.get("region"), Some("us-1"))
  assert_eq(eps[0].metadata.get("tls"), Some("true"))
  assert_eq(eps[0].metadata.get("srv_priority"), Some("10"))
  assert_eq(eps[1].host, "b.svc.local")
}
