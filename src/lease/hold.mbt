// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub using @moonsd {renew_after, hold}

///|
/// Compute renewal interval in milliseconds from a `ttl_ms` and fractional `ratio`.
/// Always returns at least `1` ms so a small TTL cannot spin.
pub fn renew_after_ratio(ttl_ms : Int32, ratio : Double) -> Int32 {
  let raw = (ttl_ms.to_double() * ratio).to_int()
  if raw < 1 {
    1
  } else if raw > ttl_ms {
    ttl_ms
  } else {
    raw
  }
}

///|
/// Keep `endpoint` registered under `service` using a resolved `@view.HoldConfig`.
/// When `config.drain_ms > 0` and the task is cancelled, it first broadcasts a zero-weight
/// `Maintenance` state and waits `drain_ms` milliseconds before deregistering.
pub async fn hold_with(
  registrar : &@moonsd.Registrar,
  service : String,
  endpoint : @moonsd.Endpoint,
  config~ : @view.HoldConfig = @view.hold_preset,
  report? : (Error) -> Unit,
) -> Unit {
  let tell = report.unwrap_or(_ => ())
  let mut lease = Some(registrar.register(service, endpoint, config.ttl_ms))
  defer (if lease is Some(held) {
    @async.protect_from_cancel(() => {
      if config.drain_ms > 0 {
        let draining = @policy.set_health(
          { ..held.endpoint, weight: 0, },
          @policy.HealthState::Maintenance,
        )
        let drain_lease = registrar.register(service, draining, config.ttl_ms) catch {
          e => {
            tell(e)
            held
          }
        }
        @async.sleep(config.drain_ms)
        registrar.deregister(drain_lease) catch {
          e => tell(e)
        }
      } else {
        registrar.deregister(held) catch {
          e => tell(e)
        }
      }
    })
  })
  let interval = renew_after_ratio(config.ttl_ms, config.renew_ratio)
  for ;; {
    @async.sleep(interval)
    match lease {
      Some(held) =>
        registrar.renew(held) catch {
          e if @async.is_being_cancelled() => raise e
          @moonsd.Refused::Expired(_) => lease = None
          e => {
            lease = None
            tell(e)
          }
        }
      None => ()
    }
    if lease is None {
      lease = Some(registrar.register(service, endpoint, config.ttl_ms)) catch {
        e if @async.is_being_cancelled() => raise e
        e => {
          tell(e)
          None
        }
      }
    }
  }
}
