// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Sort endpoints by `id` ascending and deduplicate by keeping the first occurrence.
pub fn sort_unique(
  endpoints : ArrayView[@moonsd.Endpoint],
) -> Array[@moonsd.Endpoint] {
  let copy : Array[@moonsd.Endpoint] = endpoints.to_owned()
  copy.sort_by((a, b) => a.id.compare(b.id))
  let out : Array[@moonsd.Endpoint] = []
  let mut last_id : String? = None
  for ep in copy {
    if last_id != Some(ep.id) {
      out.push(ep)
      last_id = Some(ep.id)
    }
  }
  out
}

///|
/// Google SRE *Deterministic Aperture* subsetting.
///
/// Maps `client_index` (in `0..<client_total`) onto a contiguous sliding arc of length
/// `min(subset_size, N)` on the sorted endpoint ring so that across all `client_total` clients,
/// every backend receives nearly identical fan-in (max - min <= 1) without central coordination.
pub fn subset_aperture(
  endpoints : ArrayView[@moonsd.Endpoint],
  client_index~ : Int32,
  client_total~ : Int32,
  subset_size~ : Int32,
) -> Array[@moonsd.Endpoint] {
  let sorted = sort_unique(endpoints)
  let n = sorted.length()
  if n == 0 || subset_size <= 0 {
    return []
  }
  let k = if subset_size < n { subset_size } else { n }
  if k == n || client_total <= 0 {
    return sorted[0:k].to_owned()
  }
  let idx = (client_index % client_total + client_total) % client_total
  let total = client_total.to_int64()
  let start = (idx.to_int64() * n.to_int64() / total).to_int() % n
  let out : Array[@moonsd.Endpoint] = []
  for offset in 0..<k {
    out.push(sorted[(start + offset) % n])
  }
  out
}

///|
/// FNV-1a 64-bit hash used for deterministic consistent ring anchoring.
fn fnv1a_64(text : StringView) -> UInt64 {
  let mut h : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x00000100000001b3UL
  for ch in text {
    h = h ^ ch.to_int().to_uint64()
    h = h * prime
  }
  h
}

///|
/// Consistent-hash ring subset selection anchored by `client_key`.
/// Adding or removing a single endpoint disturbs at most one slot for most clients.
pub fn subset_consistent(
  endpoints : ArrayView[@moonsd.Endpoint],
  client_key~ : StringView,
  subset_size~ : Int32,
) -> Array[@moonsd.Endpoint] {
  let sorted = sort_unique(endpoints)
  let n = sorted.length()
  if n == 0 || subset_size <= 0 {
    return []
  }
  let k = if subset_size < n { subset_size } else { n }
  if k == n {
    return sorted
  }
  let target = fnv1a_64(client_key)
  let ranked : Array[(UInt64, @moonsd.Endpoint)] = []
  for ep in sorted {
    let h = fnv1a_64(ep.id[:])
    ranked.push((h - target, ep))
  }
  ranked.sort_by((a, b) => a.0.compare(b.0))
  let out : Array[@moonsd.Endpoint] = []
  for i in 0..<k {
    out.push(ranked[i].1)
  }
  out
}
