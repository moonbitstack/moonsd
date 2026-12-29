// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Graceful lease guard supporting two-phase rolling-deploy drain:
/// first re-registers the endpoint in `Maintenance` state with weight `0` so downstream
/// `View` instances stop routing new traffic, waits `drain_ms` milliseconds for in-flight
/// requests to complete, then removes the lease.
struct LeaseHold {
  registrar : &@moonsd.Registrar
  mut lease : @moonsd.Lease
  mut draining : Bool
  mut closed : Bool
}

///|
/// Acquire a live lease for `endpoint` under `service`.
pub async fn LeaseHold::acquire(
  registrar : &@moonsd.Registrar,
  service : String,
  endpoint : @moonsd.Endpoint,
  ttl~ : Int32 = @moonsd.ttl,
) -> LeaseHold {
  let lease = registrar.register(service, endpoint, ttl)
  { registrar, lease, draining: false, closed: false, }
}

///|
/// Return the currently held lease.
pub fn LeaseHold::lease(self : LeaseHold) -> @moonsd.Lease {
  self.lease
}

///|
/// Return true once `mark_draining` has been called.
pub fn LeaseHold::is_draining(self : LeaseHold) -> Bool {
  self.draining
}

///|
/// Transition the registered endpoint to `Maintenance` with weight `0` and wait `drain_ms`
/// milliseconds so downstream consumers drain traffic before deregistration.
pub async fn LeaseHold::mark_draining(
  self : LeaseHold,
  drain_ms~ : Int32 = 0,
) -> Unit {
  if self.closed || self.draining {
    return
  }
  self.draining = true
  let draining_ep = @policy.set_health(
    { ..self.lease.endpoint, weight: 0, },
    @policy.HealthState::Maintenance,
  )
  self.lease = self.registrar.register(
    self.lease.service,
    draining_ep,
    self.lease.ttl,
  )
  if drain_ms > 0 {
    @async.sleep(drain_ms)
  }
}

///|
/// Deregister the lease immediately (idempotent if already closed).
pub async fn LeaseHold::deregister(self : LeaseHold) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  self.registrar.deregister(self.lease)
}

///|
/// Acquire a lease, run `body`, then gracefully drain and deregister on exit (normal or error).
pub async fn[T] with_lease(
  registrar : &@moonsd.Registrar,
  service : String,
  endpoint : @moonsd.Endpoint,
  ttl~ : Int32 = @moonsd.ttl,
  drain_ms~ : Int32 = 0,
  report? : (Error) -> Unit,
  body : async (LeaseHold) -> T,
) -> T {
  let tell = report.unwrap_or(_ => ())
  let guard_hold = LeaseHold::acquire(registrar, service, endpoint, ttl~)
  defer @async.protect_from_cancel(() => {
    guard_hold.mark_draining(drain_ms~) catch {
      e => tell(e)
    }
    guard_hold.deregister() catch {
      e => tell(e)
    }
  })
  body(guard_hold)
}
