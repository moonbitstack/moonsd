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
