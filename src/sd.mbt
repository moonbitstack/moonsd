// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// How long `View::follow` waits before watching again after a watcher fails, in milliseconds.
pub let retry : Int32 = 1000

///|
/// How long `hold` waits between two renewals of a lease of `ttl` milliseconds: a third, the
/// interval a lease needs to survive two lost renewals. Never zero, so a tiny `ttl` does not
/// turn the loop into a spin.
pub fn renew_after(ttl : Int32) -> Int32 {
  let third = ttl / 3
  if third < 1 {
    1
  } else {
    third
  }
}

///|
/// Delta between two endpoint snapshots, for connection pools to warm new backends and evict gone ones.
#derive(Eq, Debug)
pub(all) struct ViewDiff {
  added : Array[Endpoint]
  updated : Array[Endpoint]
  removed : Array[Endpoint]
}

///|
pub extend ViewDiff with Eq::{equal, not_equal}

///|
pub extend ViewDiff with Debug::{to_repr}

///|
pub fn ViewDiff::is_empty(self : ViewDiff) -> Bool {
  self.added.is_empty() && self.updated.is_empty() && self.removed.is_empty()
}

///|
/// Compute added, updated, and removed endpoints between `prev` and `next` snapshots keyed by `id`.
pub fn diff_endpoints(
  prev : ArrayView[Endpoint],
  next : ArrayView[Endpoint],
) -> ViewDiff {
  let old_map : Map[String, Endpoint] = Map([])
  for ep in prev {
    old_map[ep.id] = ep
  }
  let new_map : Map[String, Endpoint] = Map([])
  let added : Array[Endpoint] = []
  let updated : Array[Endpoint] = []
  for ep in next {
    new_map[ep.id] = ep
    match old_map.get(ep.id) {
      None => added.push(ep)
      Some(old) => if old != ep { updated.push(ep) }
    }
  }
  let removed : Array[Endpoint] = []
  for ep in prev {
    if !new_map.contains(ep.id) {
      removed.push(ep)
    }
  }
  { added, updated, removed, }
}

///|
/// Return true when an incoming snapshot should be rejected by the panic threshold guard.
/// When `threshold <= 0.0` or the previous snapshot is empty, the guard does not trigger.
pub fn should_panic(
  prev_count : Int32,
  next_count : Int32,
  threshold : Double,
) -> Bool {
  if threshold <= 0.0 || prev_count <= 0 {
    return false
  }
  next_count.to_double() < prev_count.to_double() * threshold
}

///|
/// Keep `endpoint` registered under `service` until the task is cancelled, then remove it.
///
/// It renews every `renew_after(ttl)` milliseconds, a third of the lease. The first `register`
/// failing is raised: nothing has been announced, and the caller should hear. After that a
/// failure is a backend that went away, which is no reason to stop serving: it goes to `report`
/// and the next round registers again, so the endpoint comes back with the backend.
pub async fn hold(
  registrar : &Registrar,
  service : String,
  endpoint : Endpoint,
  ttl~ : Int32 = ttl,
  report? : (Error) -> Unit,
) -> Unit {
  let tell = report.unwrap_or(_ => ())
  let mut lease = Some(registrar.register(service, endpoint, ttl))
  defer (if lease is Some(held) {
    @async.protect_from_cancel(() => {
      registrar.deregister(held) catch {
        e => tell(e)
      }
    })
  })
  for ;; {
    @async.sleep(renew_after(ttl))
    match lease {
      Some(held) =>
        registrar.renew(held) catch {
          e if @async.is_being_cancelled() => raise e
          Expired(_) => lease = None
          e => {
            lease = None
            tell(e)
          }
        }
      None => ()
    }
    if lease is None {
      lease = Some(registrar.register(service, endpoint, ttl)) catch {
        e if @async.is_being_cancelled() => raise e
        e => {
          tell(e)
          None
        }
      }
    }
  }
}

///|
/// The latest word on a service, readable without waiting: one task runs `follow`, and the
/// request path reads `endpoints`. Choosing an endpoint must not cost a round trip.
struct View {
  mut latest : Update
  panic_threshold : Double
  mut panic_active : Bool
  on_diff : ((ViewDiff) -> Unit)?
  on_panic : ((Int32, Int32) -> Unit)?
}

///|
pub fn View::new(
  panic_threshold~ : Double = 0.0,
  on_diff? : (ViewDiff) -> Unit,
  on_panic? : (Int32, Int32) -> Unit,
) -> View {
  {
    latest: { endpoints: [], revision: 0L, },
    panic_threshold,
    panic_active: false,
    on_diff,
    on_panic,
  }
}

///|
/// The endpoints as last heard; empty until the first update.
pub fn View::endpoints(self : View) -> Array[Endpoint] {
  self.latest.endpoints
}

///|
/// The revision of the last update, `0` until the first.
pub fn View::revision(self : View) -> Int64 {
  self.latest.revision
}

///|
/// The number of endpoints in the latest snapshot.
pub fn View::len(self : View) -> Int32 {
  self.latest.endpoints.length()
}

///|
/// Return true when the latest snapshot carries no endpoints.
pub fn View::is_empty(self : View) -> Bool {
  self.latest.endpoints.is_empty()
}

///|
/// Return true when the last incoming snapshot was held back by the panic threshold guard.
pub fn View::in_panic(self : View) -> Bool {
  self.panic_active
}

///|
/// Index access into the latest endpoint snapshot.
#alias("_[_]")
pub fn View::at(self : View, index : Int32) -> Endpoint {
  self.latest.endpoints[index]
}

///|
/// Iterate over endpoints in the latest snapshot.
pub fn View::iter(self : View) -> Iter[Endpoint] {
  self.latest.endpoints.iter()
}

///|
/// Apply an incoming snapshot to this view, enforcing the panic threshold and firing diff hooks.
/// Returns `true` if the snapshot was applied, `false` if held back by panic protection.
pub fn View::apply(self : View, update : Update) -> Bool {
  let prev = self.latest.endpoints
  let next = update.endpoints
  if should_panic(prev.length(), next.length(), self.panic_threshold) {
    self.panic_active = true
    if self.on_panic is Some(cb) {
      cb(prev.length(), next.length())
    }
    return false
  }
  self.panic_active = false
  let diff = diff_endpoints(prev, next)
  self.latest = update
  if !diff.is_empty() && self.on_diff is Some(cb) {
    cb(diff)
  }
  true
}

///|
/// Keep this view on `service` until the task is cancelled. When a watcher fails the view keeps
/// what it last heard, since a stale list beats none, tells `report`, and watches again after
/// `retry` milliseconds.
pub async fn View::follow(
  self : View,
  discovery : &Discovery,
  service : String,
  retry~ : Int32 = retry,
  report? : (Error) -> Unit,
) -> Unit {
  let tell = report.unwrap_or(_ => ())
  for ;; {
    follow_once(self, discovery, service) catch {
      e if @async.is_being_cancelled() => raise e
      e => tell(e)
    }
    @async.sleep(retry)
  }
}

///|
async fn follow_once(
  view : View,
  discovery : &Discovery,
  service : String,
) -> Unit {
  let watcher = discovery.watch(service)
  defer watcher.close()
  for ;; {
    ignore(view.apply(watcher.next()))
  }
}
