// Formal Z3 laws for etcd client invariants (8 theorems).

///|
/// Proof 1: rounding a non-negative millisecond TTL up to whole seconds never
/// expires earlier than the requested duration.
pub fn law_lease_no_early_expire(
  ttl_ms : Int64,
) -> Int64 where {
  proof_require: ttl_ms >= 0L && ttl_ms <= 1000000000L,
  proof_ensure: s => s * 1000L >= ttl_ms,
} {
  (ttl_ms + 999L) / 1000L
}

///|
/// Proof 2: rounding up is tight — it adds strictly less than one full second.
pub fn law_lease_tight_bound(
  ttl_ms : Int64,
) -> Int64 where {
  proof_require: ttl_ms >= 0L && ttl_ms <= 1000000000L,
  proof_ensure: s => s * 1000L < ttl_ms + 1000L,
} {
  (ttl_ms + 999L) / 1000L
}

///|
/// Proof 3: watch resume revision (`last_rev + 1`) is strictly greater than the
/// last delivered revision, preventing duplicate delivery.
pub fn law_watch_resume_no_dup(
  last_rev : Int64,
) -> Int64 where {
  proof_require: last_rev >= 0L && last_rev < 9000000000000000000L,
  proof_ensure: next => next > last_rev,
} {
  last_rev + 1L
}

///|
/// Proof 4: watch resume revision (`last_rev + 1`) leaves no gap before any
/// strictly later revision `next_rev`.
pub fn law_watch_resume_no_gap(
  last_rev : Int64,
  next_rev : Int64,
) -> Int64 where {
  proof_require: last_rev >= 0L &&
  last_rev < 9000000000000000000L &&
  next_rev > last_rev,
  proof_ensure: start => next_rev >= start,
} {
  last_rev + 1L
}

///|
/// Proof 5: prefix byte increment preserves strict lexicographic upper bound
/// for any non-0xFF trailing byte.
pub fn law_prefix_byte_upper(
  b : Int32,
) -> Int32 where {
  proof_require: b >= 0 && b < 255,
  proof_ensure: up => up > b && up <= 255,
} {
  b + 1
}

///|
/// Proof 6: all-0xFF overflow termination — when a byte equals 255 it cannot be
/// incremented in place without exceeding a single byte.
pub fn law_prefix_ff_overflow(
  b : Int32,
) -> Int32 where {
  proof_require: b == 255,
  proof_ensure: up => up > 255,
} {
  b + 1
}

///|
/// Proof 7: RwLock `create_revision` partial order guarantees asymmetry — if
/// holder A strictly precedes waiter B, B cannot strictly precede A.
pub fn law_rwlock_rev_antisym(
  rev_a : Int64,
  rev_b : Int64,
) -> Bool where {
  proof_require: rev_a >= 0L && rev_b >= 0L && rev_a < rev_b,
  proof_ensure: ok => ok,
} {
  !(rev_b < rev_a)
}

///|
/// Proof 8: STM optimistic conflict detection — any concurrent modification
/// changes `mod_revision` away from the observed revision and triggers abort.
pub fn law_stm_conflict_detected(
  obs_rev : Int64,
  cur_rev : Int64,
) -> Bool where {
  proof_require: obs_rev >= 0L && cur_rev > obs_rev,
  proof_ensure: conflict => conflict,
} {
  cur_rev != obs_rev
}
