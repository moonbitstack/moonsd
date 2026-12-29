///|
pub fn clamp_ttl(
  ttl : Int32,
) -> Int32 where {
  proof_ensure: r => valid_ttl(r),
} {
  if ttl < 1 {
    1
  } else if ttl > 3600000 {
    3600000
  } else {
    ttl
  }
}

///|
#proof_pure
pub fn renew_interval(ttl : Int32) -> Int32 {
  if ttl <= 3 {
    1
  } else {
    ttl / 3
  }
}

///|
pub fn next_revision(
  current : Int32,
) -> Int32 where {
  proof_require: current >= 0,
  proof_ensure: r => r > current,
} {
  current + 1
}

///|
pub fn renew_within_ttl(
  ttl : Int32,
) -> Bool where {
  proof_require: valid_ttl(ttl),
  proof_ensure: r => r,
} {
  let interval = if ttl <= 3 { 1 } else { ttl / 3 }
  interval >= 1 && interval <= ttl
}

///|
#proof_pure
pub fn health_meet(a : Int32, b : Int32) -> Int32 {
  if a <= b {
    a
  } else {
    b
  }
}

///|
pub fn health_meet_idempotent(
  a : Int32,
) -> Bool where {
  proof_require: valid_health_rank(a),
  proof_ensure: r => r,
} {
  health_meet(a, a) == a
}

///|
pub fn health_meet_commutative(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: valid_health_rank(a) && valid_health_rank(b),
  proof_ensure: r => r,
} {
  health_meet(a, b) == health_meet(b, a)
}

///|
pub fn health_meet_associative(
  a : Int32,
  b : Int32,
  c : Int32,
) -> Bool where {
  proof_require: valid_health_rank(a) &&
  valid_health_rank(b) &&
  valid_health_rank(c),
  proof_ensure: r => r,
} {
  health_meet(health_meet(a, b), c) == health_meet(a, health_meet(b, c))
}

///|
pub fn panic_keeps_non_empty(
  prev : Int32,
  next : Int32,
  threshold_pct : Int32,
) -> Int32 where {
  proof_require: prev > 0 &&
  next >= 0 &&
  threshold_pct >= 1 &&
  threshold_pct <= 100,
  proof_ensure: r => r > 0,
} {
  if next * 100 < prev * threshold_pct {
    prev
  } else if next == 0 {
    prev
  } else {
    next
  }
}

///|
pub fn aperture_size_bound(
  n : Int32,
  k : Int32,
) -> Int32 where {
  proof_require: n >= 0 && k >= 0,
  proof_ensure: r => r >= 0 && r <= n && r <= k,
} {
  if k < n {
    k
  } else {
    n
  }
}

///|
pub fn revision_monotone(
  start : Int32,
  delta : Int32,
) -> Bool where {
  proof_require: start >= 0 &&
  delta >= 0 &&
  start <= 1000000000 &&
  delta <= 1000000000,
  proof_ensure: r => r,
} {
  start + delta >= start
}
