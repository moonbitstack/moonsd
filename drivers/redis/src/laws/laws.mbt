// Formal verification laws for moonredis slot hashing, streaming frame quotas,
// cluster redirect termination, and retry backoff bounds.

///|
/// 1. CRC16 modulo 16384 always produces a slot inside `[0, 16384)`.
pub fn slot_in_bounds(
  crc : Int32,
) -> Int32 where {
  proof_require: crc >= 0 && crc <= 65535,
  proof_ensure: r => valid_slot(r),
} {
  crc % 16384
}

///|
/// 2. Empty hash tag `{}` (`stop <= start + 1`) selects full-key hashing (`0`).
pub fn empty_tag_fallback(
  start : Int32,
  stop : Int32,
) -> Int32 where {
  proof_require: start >= 0 && stop >= start,
  proof_ensure: r => {
    (stop <= start + 1 && r == 0) || (stop > start + 1 && r == 1)
  },
} {
  if stop > start + 1 {
    1
  } else {
    0
  }
}

///|
/// 3. Valid hash tag slice bounds stay strictly inside `[0, len)` with non-empty inner tag.
pub fn leftmost_tag_valid(
  start : Int32,
  stop : Int32,
  len : Int32,
) -> Bool where {
  proof_require: len >= 0 && start >= 0 && stop > start + 1 && stop < len,
  proof_ensure: r => r,
} {
  let inner_start = start + 1
  inner_start >= 1 && inner_start < stop && stop < len
}

///|
/// 4. Streaming frame remaining byte quota is monotonically non-increasing and non-negative.
pub fn frame_quota_step(
  remaining : Int32,
  chunk : Int32,
) -> Int32 where {
  proof_require: valid_budget(remaining) && chunk >= 0,
  proof_ensure: r => r >= 0 && r <= remaining,
} {
  if chunk >= remaining {
    0
  } else {
    remaining - chunk
  }
}

///|
/// 5. Adjacent ordered cluster slot ranges `[s1, e1]` and `[s2, e2]` with `e1 < s2`
/// are strictly disjoint for every slot `x`.
pub fn slot_ranges_disjoint(
  s1 : Int32,
  e1 : Int32,
  s2 : Int32,
  e2 : Int32,
  x : Int32,
) -> Bool where {
  proof_require: s1 <= e1 && e1 < s2 && s2 <= e2,
  proof_ensure: r => r,
} {
  !((x >= s1 && x <= e1) && x >= s2 && x <= e2)
}

///|
/// 6. Two contiguous ranges `[0, mid]` and `[mid + 1, 16383]` cover every valid slot.
pub fn slot_ranges_cover_all(
  mid : Int32,
  slot : Int32,
) -> Bool where {
  proof_require: mid >= 0 && mid < 16383 && valid_slot(slot),
  proof_ensure: r => r,
} {
  (slot >= 0 && slot <= mid) || (slot >= mid + 1 && slot <= 16383)
}

///|
/// 7. Redirect step strictly decrements positive remaining redirect budget until zero.
pub fn redirect_step(
  remaining : Int32,
) -> Int32 where {
  proof_require: remaining > 0 && remaining <= 16,
  proof_ensure: r => r >= 0 && r < remaining,
} {
  remaining - 1
}

///|
/// 8. Clamping retry backoff delay always keeps it within `[0, max_delay]`.
pub fn backoff_delay_capped(
  raw : Int32,
  max_delay : Int32,
) -> Int32 where {
  proof_require: max_delay >= 0,
  proof_ensure: r => valid_delay(r, max_delay),
} {
  if raw < 0 {
    0
  } else if raw > max_delay {
    max_delay
  } else {
    raw
  }
}
