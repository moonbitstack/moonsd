// Compile-time Z3 theorems locking down moonconsul's core state-machine and
// numeric invariants (`moon prove src/laws`).

///|
pub fn blocking_zero_lifts_to_one(
  last : Int32,
  seen : Int32,
) -> Int32 where {
  proof_require: last == 0 && seen == 0,
  proof_ensure: r => r == 1,
} {
  if seen < last {
    0
  } else if seen == 0 {
    1
  } else {
    seen
  }
}

///|
pub fn blocking_rollback_resets_to_zero(
  last : Int32,
  seen : Int32,
) -> Int32 where {
  proof_require: last >= 0 && seen >= 0 && seen < last,
  proof_ensure: r => r == 0,
} {
  if seen < last {
    0
  } else if seen == 0 {
    1
  } else {
    seen
  }
}

///|
pub fn blocking_advance_preserves_seen(
  last : Int32,
  seen : Int32,
) -> Int32 where {
  proof_require: last >= 0 && seen > last,
  proof_ensure: r => r == seen,
} {
  if seen < last {
    0
  } else if seen == 0 {
    1
  } else {
    seen
  }
}

///|
pub fn monotonic_rev_never_decreases(
  prev : Int32,
  seen : Int32,
) -> Int32 where {
  proof_require: prev >= 0 && prev < 1_000_000_000 && seen >= 0,
  proof_ensure: r => r > prev,
} {
  if seen > prev {
    seen
  } else {
    prev + 1
  }
}

///|
pub fn session_ttl_clamp_min_ten_seconds(
  ttl_ms : Int32,
) -> Int32 where {
  proof_require: ttl_ms >= -1_000_000_000 && ttl_ms <= 1_000_000_000,
  proof_ensure: r => r >= 10_000,
} {
  if ttl_ms < 10_000 {
    10_000
  } else {
    ttl_ms
  }
}

///|
pub fn session_renew_strictly_before_ttl(
  ttl_ms : Int32,
) -> Int32 where {
  proof_require: ttl_ms >= 10_000 && ttl_ms <= 1_000_000_000,
  proof_ensure: r => r > 0 && r < ttl_ms,
} {
  ttl_ms / 2
}

///|
pub fn semaphore_holders_bounded_by_limit(
  held : Int32,
  limit : Int32,
) -> Int32 where {
  proof_require: limit >= 1 && limit <= 1_000_000 && held >= 0 && held <= limit,
  proof_ensure: r => r >= 0 && r <= limit,
} {
  if held < limit {
    held + 1
  } else {
    held
  }
}

///|
pub fn agent_effective_weight_non_negative(
  raw : Int32,
) -> Int32 where {
  proof_require: raw >= -1_000_000_000 && raw <= 1_000_000_000,
  proof_ensure: r => r >= 0,
} {
  if raw < 0 {
    0
  } else {
    raw
  }
}

///|
pub fn vivaldi_rtt_non_negative(
  dist : Int32,
  adj : Int32,
) -> Int32 where {
  proof_require: dist >= -1_000_000_000 &&
  dist <= 1_000_000_000 &&
  adj >= -1_000_000_000 &&
  adj <= 1_000_000_000,
  proof_ensure: r => r >= 0,
} {
  let adjusted = dist + adj
  if adjusted > 0 {
    adjusted
  } else if dist > 0 {
    dist
  } else {
    0
  }
}
