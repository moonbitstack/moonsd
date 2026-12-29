// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Metadata keys for hierarchical topology locality.
pub let region_key : String = "region"

///|
pub let zone_key : String = "zone"

///|
pub let subzone_key : String = "subzone"

///|
/// Hierarchical deployment locality following Envoy `LocalityLbEndpoints`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Locality {
  region : String
  zone : String
  subzone : String
}

///|
pub extend Locality with Eq::{equal, not_equal}

///|
pub extend Locality with Debug::{to_repr}

///|
pub extend Locality with ToJson::{to_json}

///|
pub extend Locality with @json.FromJson::{from_json}

///|
pub fn Locality::new(
  region~ : String = "",
  zone~ : String = "",
  subzone~ : String = "",
) -> Locality {
  { region, zone, subzone, }
}

///|
/// Check whether two localities share the same non-empty region.
pub fn Locality::same_region(self : Locality, other : Locality) -> Bool {
  self.region != "" && self.region == other.region
}

///|
/// Check whether two localities share the same non-empty region and zone.
pub fn Locality::same_zone(self : Locality, other : Locality) -> Bool {
  self.same_region(other) && self.zone != "" && self.zone == other.zone
}

///|
/// Check whether two localities match down to a non-empty subzone.
pub fn Locality::same_subzone(self : Locality, other : Locality) -> Bool {
  self.same_zone(other) && self.subzone != "" && self.subzone == other.subzone
}

///|
/// Extract locality from an endpoint's metadata.
pub fn locality_of(endpoint : @moonsd.Endpoint) -> Locality {
  {
    region: endpoint.metadata.get(region_key).unwrap_or(""),
    zone: endpoint.metadata.get(zone_key).unwrap_or(""),
    subzone: endpoint.metadata.get(subzone_key).unwrap_or(""),
  }
}

///|
/// Return a copy of `endpoint` tagged with `locality`.
pub fn with_locality(
  endpoint : @moonsd.Endpoint,
  locality : Locality,
) -> @moonsd.Endpoint {
  let meta = endpoint.metadata.copy()
  if locality.region != "" {
    meta[region_key] = locality.region
  }
  if locality.zone != "" {
    meta[zone_key] = locality.zone
  }
  if locality.subzone != "" {
    meta[subzone_key] = locality.subzone
  }
  { ..endpoint, metadata: meta, }
}

///|
/// Declarative metadata predicate for filtering endpoints.
#derive(Eq, Debug)
pub(all) struct Selector {
  labels : Map[String, String]
  required_keys : Array[String]
  min_version : String?
}

///|
pub extend Selector with Eq::{equal, not_equal}

///|
pub extend Selector with Debug::{to_repr}

///|
pub fn Selector::new(
  labels? : Map[String, String],
  required_keys? : Array[String],
  min_version? : String,
) -> Selector {
  {
    labels: labels.unwrap_or(Map([])),
    required_keys: required_keys.unwrap_or([]),
    min_version,
  }
}

///|
fn parse_semver(text : StringView) -> (Int32, Int32, Int32)? {
  let parts = text.split(".").collect()
  if parts.length() == 0 || parts.length() > 3 {
    return None
  }
  let nums : Array[Int32] = []
  for part in parts {
    let n = @string.parse_int(part) catch { _ => return None }
    nums.push(n)
  }
  let major = nums[0]
  let minor = if nums.length() > 1 { nums[1] } else { 0 }
  let patch = if nums.length() > 2 { nums[2] } else { 0 }
  Some((major, minor, patch))
}

///|
fn version_ge(actual : StringView, minimum : StringView) -> Bool {
  match (parse_semver(actual), parse_semver(minimum)) {
    (Some((a1, a2, a3)), Some((m1, m2, m3))) =>
      if a1 != m1 {
        a1 > m1
      } else if a2 != m2 {
        a2 > m2
      } else {
        a3 >= m3
      }
    _ => actual.to_owned() >= minimum.to_owned()
  }
}

///|
/// Return true when `endpoint` satisfies all predicates in `self`.
pub fn Selector::matches(self : Selector, endpoint : @moonsd.Endpoint) -> Bool {
  for k, v in self.labels {
    match endpoint.metadata.get(k) {
      Some(actual) if actual == v => ()
      _ => return false
    }
  }
  for k in self.required_keys {
    if !endpoint.metadata.contains(k) {
      return false
    }
  }
  if self.min_version is Some(min_v) {
    match endpoint.metadata.get("version") {
      Some(actual) if version_ge(actual[:], min_v[:]) => ()
      _ => return false
    }
  }
  true
}

///|
/// Filter `endpoints` to those matching `self`.
pub fn Selector::filter(
  self : Selector,
  endpoints : ArrayView[@moonsd.Endpoint],
) -> Array[@moonsd.Endpoint] {
  let out : Array[@moonsd.Endpoint] = []
  for ep in endpoints {
    if self.matches(ep) {
      out.push(ep)
    }
  }
  out
}

///|
fn sum_weight(endpoints : ArrayView[@moonsd.Endpoint]) -> Int32 {
  let mut total = 0
  for ep in endpoints {
    total = total + effective_weight(ep)
  }
  total
}

///|
/// Cascading locality-aware endpoint routing:
/// 1. Same subzone (if `local.subzone` is set)
/// 2. Same zone (if `local.zone` is set)
/// 3. Same region (if `local.region` is set)
/// 4. Global fallback
///
/// Only routable endpoints contribute to `min_healthy_weight`. When a tier meets or exceeds
/// `min_healthy_weight`, routing stops at that tier. Otherwise the next broader tier is merged in.
pub fn route_locality(
  endpoints : ArrayView[@moonsd.Endpoint],
  home~ : Locality,
  min_healthy_weight~ : Int32 = 1,
) -> Array[@moonsd.Endpoint] {
  let routable = filter_routable(endpoints)
  if routable.is_empty() {
    return []
  }
  let target = if min_healthy_weight < 1 { 1 } else { min_healthy_weight }
  let result : Array[@moonsd.Endpoint] = []
  let seen : Map[String, Bool] = Map([])
  let add_tier = fn(match_fn : (Locality) -> Bool) {
    for ep in routable {
      if !seen.contains(ep.id) && match_fn(locality_of(ep)) {
        seen[ep.id] = true
        result.push(ep)
      }
    }
  }
  if home.subzone != "" {
    add_tier(loc => home.same_subzone(loc))
    if sum_weight(result) >= target {
      return result
    }
  }
  if home.zone != "" {
    add_tier(loc => home.same_zone(loc))
    if sum_weight(result) >= target {
      return result
    }
  }
  if home.region != "" {
    add_tier(loc => home.same_region(loc))
    if sum_weight(result) >= target {
      return result
    }
  }
  add_tier(_ => true)
  result
}
