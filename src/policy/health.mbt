// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Metadata key used to store an endpoint's health state.
pub let health_key : String = "health"

///|
/// Default weight multiplier applied to `Warning` endpoints.
pub let default_warning_scale : Double = 0.5

///|
/// Bounded meet-semilattice for instance health:
/// `Passing (3) > Warning (2) > Maintenance (1) > Critical (0)`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum HealthState {
  Passing
  Warning
  Maintenance
  Critical
}

///|
pub extend HealthState with Eq::{equal, not_equal}

///|
pub extend HealthState with Debug::{to_repr}

///|
pub extend HealthState with ToJson::{to_json}

///|
pub extend HealthState with @json.FromJson::{from_json}

///|
/// Numeric lattice rank: higher is healthier.
pub fn HealthState::rank(self : HealthState) -> Int32 {
  match self {
    Passing => 3
    Warning => 2
    Maintenance => 1
    Critical => 0
  }
}

///|
/// Decode a rank back to a `HealthState`. Out-of-range values clamp to the nearest bound.
pub fn HealthState::from_rank(rank : Int32) -> HealthState {
  if rank >= 3 {
    Passing
  } else if rank == 2 {
    Warning
  } else if rank == 1 {
    Maintenance
  } else {
    Critical
  }
}

///|
/// Greatest lower bound (most severe of two health states).
/// Satisfies associativity, commutativity, and idempotency.
pub fn HealthState::meet(
  self : HealthState,
  other : HealthState,
) -> HealthState {
  if self.rank() <= other.rank() {
    self
  } else {
    other
  }
}

///|
/// Least upper bound (healthiest of two health states).
pub fn HealthState::join(
  self : HealthState,
  other : HealthState,
) -> HealthState {
  if self.rank() >= other.rank() {
    self
  } else {
    other
  }
}

///|
/// Whether an endpoint in this state may receive new traffic.
pub fn HealthState::is_routable(self : HealthState) -> Bool {
  match self {
    Passing | Warning => true
    Maintenance | Critical => false
  }
}

///|
pub impl Show for HealthState with fn output(self, logger) {
  let text = match self {
    Passing => "passing"
    Warning => "warning"
    Maintenance => "maintenance"
    Critical => "critical"
  }
  logger.write_string(text)
}

///|
pub extend HealthState with Show::{to_string, output}

///|
/// Parse a health state label (case-insensitive). Unknown values default to `Passing`.
pub fn HealthState::parse(text : StringView) -> HealthState {
  match text.to_lower() {
    "passing" | "healthy" | "ok" => Passing
    "warning" | "degraded" | "warn" => Warning
    "maintenance" | "draining" | "drain" => Maintenance
    "critical" | "unhealthy" | "fail" => Critical
    _ => Passing
  }
}

///|
/// Aggregate multiple probe states using `meet`. Empty input defaults to `Passing`.
pub fn aggregate_health(states : ArrayView[HealthState]) -> HealthState {
  let mut acc = HealthState::Passing
  for s in states {
    acc = acc.meet(s)
  }
  acc
}

///|
/// Read the health state carried in an endpoint's metadata (defaults to `Passing`).
pub fn health_of(endpoint : @moonsd.Endpoint) -> HealthState {
  match endpoint.metadata.get(health_key) {
    Some(value) => HealthState::parse(value[:])
    None => Passing
  }
}

///|
/// Return a copy of `endpoint` with its health metadata updated.
pub fn set_health(
  endpoint : @moonsd.Endpoint,
  state : HealthState,
) -> @moonsd.Endpoint {
  let meta = endpoint.metadata.copy()
  meta[health_key] = state.to_string()
  { ..endpoint, metadata: meta, }
}

///|
/// Compute the effective traffic weight of an endpoint after applying health scaling.
/// `Maintenance` and `Critical` always yield `0`. `Warning` scales by `warning_scale`
/// (clamped to `[0.0, 1.0]`).
pub fn effective_weight(
  endpoint : @moonsd.Endpoint,
  warning_scale~ : Double = default_warning_scale,
) -> Int32 {
  let raw = if endpoint.weight < 0 { 0 } else { endpoint.weight }
  match health_of(endpoint) {
    Passing => raw
    Warning => {
      let scale = if warning_scale < 0.0 {
        0.0
      } else if warning_scale > 1.0 {
        1.0
      } else {
        warning_scale
      }
      let scaled = (raw.to_double() * scale).to_int()
      if raw > 0 && scale > 0.0 && scaled < 1 {
        1
      } else {
        scaled
      }
    }
    Maintenance | Critical => 0
  }
}

///|
/// Filter endpoints to only those that are routable (`Passing` or `Warning`).
pub fn filter_routable(
  endpoints : ArrayView[@moonsd.Endpoint],
) -> Array[@moonsd.Endpoint] {
  let out : Array[@moonsd.Endpoint] = []
  for ep in endpoints {
    if health_of(ep).is_routable() {
      out.push(ep)
    }
  }
  out
}

///|
/// Filter endpoints to only those in `Passing` state.
pub fn filter_passing(
  endpoints : ArrayView[@moonsd.Endpoint],
) -> Array[@moonsd.Endpoint] {
  let out : Array[@moonsd.Endpoint] = []
  for ep in endpoints {
    if health_of(ep) == Passing {
      out.push(ep)
    }
  }
  out
}
