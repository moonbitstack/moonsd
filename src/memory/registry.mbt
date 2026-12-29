// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct Held {
  endpoint : @moonsd.Endpoint
  token : String
  mut expires : Int64?
}

///|
/// A registry in this process: for tests, for a single-process deployment, and as the worked
/// example of the contract.
///
/// With a `now` clock a lease ends `ttl` milliseconds after its last renewal, noticed by the next
/// call that looks and by `sweep`; without one nothing expires, because this package reads no
/// clock of its own.
struct Registry {
  services : Map[String, Map[String, Held]]
  followers : Map[String, Array[Follower]]
  now : (() -> Int64)?
  mut revision : Int64
  mut seq : Int64
}

///|
pub fn Registry::new(now? : () -> Int64) -> Registry {
  { services: Map([]), followers: Map([]), now, revision: 0L, seq: 0L, }
}

///|
fn Registry::update(self : Registry, service : String) -> @moonsd.Update {
  let endpoints = match self.services.get(service) {
    Some(held) => {
      let list = held.values().map(h => h.endpoint).collect()
      list.sort_by((a, b) => a.id.compare(b.id))
      list
    }
    None => []
  }
  { endpoints, revision: self.revision, }
}

///|
/// Update the health state metadata of a currently registered endpoint and notify watchers.
/// Returns `true` if the endpoint was found and updated.
pub fn Registry::set_health(
  self : Registry,
  service : String,
  id : String,
  state : @policy.HealthState,
) -> Bool {
  match self.services.get(service) {
    Some(held) =>
      match held.get(id) {
        Some(entry) => {
          held[id] = {
            ..entry,
            endpoint: @policy.set_health(entry.endpoint, state),
          }
          self.changed(service)
          true
        }
        None => false
      }
    None => false
  }
}

///|
/// Chaos hook: immediately expire a registered endpoint's lease and notify watchers.
/// Returns `true` if the endpoint existed and was removed.
pub fn Registry::force_expire(
  self : Registry,
  service : String,
  id : String,
) -> Bool {
  match self.services.get(service) {
    Some(held) if held.contains(id) => {
      held.remove(id)
      self.changed(service)
      true
    }
    _ => false
  }
}

///|
/// Chaos hook: close all active watcher queues for `service` to simulate a transport reset.
/// Returns the number of watchers reset.
pub fn Registry::inject_reset(self : Registry, service : String) -> Int32 {
  match self.followers.get(service) {
    Some(list) => {
      let count = list.length()
      for one in list {
        one.queue.close()
      }
      self.followers[service] = []
      count
    }
    None => 0
  }
}

///|
/// A service changed: number the change and tell whoever follows it.
fn Registry::changed(self : Registry, service : String) -> Unit {
  self.revision = self.revision + 1L
  let update = self.update(service)
  if self.followers.get(service) is Some(list) {
    for one in list {
      ignore(one.queue.try_put(update)) catch {
        _ => ()
      }
    }
  }
}

///|
/// Drop every lease past its time.
pub fn Registry::sweep(self : Registry) -> Unit {
  guard self.now is Some(clock) else { return }
  let now = clock()
  for service, held in self.services {
    let gone = held
      .iter()
      .filter(kv => kv.1.expires is Some(at) && at <= now)
      .map(kv => kv.0)
      .collect()
    for id in gone {
      held.remove(id)
    }
    if gone.length() > 0 {
      self.changed(service)
    }
  }
}

///|
/// The services that have an endpoint.
pub fn Registry::services(self : Registry) -> Array[String] {
  self.services.iter().filter(kv => kv.1.length() > 0).map(kv => kv.0).collect()
}

///|
/// The revision, which grows with every change.
pub fn Registry::revision(self : Registry) -> Int64 {
  self.revision
}

///|
/// Serialize the registry state directly to `@json.Json`.
pub fn Registry::to_json(self : Registry) -> @json.Json {
  let services : Map[String, Array[@moonsd.Endpoint]] = Map([])
  for name in self.services() {
    services[name] = self.update(name).endpoints
  }
  let revision = self.revision
  {
    "revision": Json::number(revision.to_double(), repr=revision.to_string()),
    "services": Json(services),
  }
}

///|
/// Restore a registry directly from a `@json.Json` document produced by `to_json`.
pub fn Registry::from_json(
  doc : @json.Json,
  now? : () -> Int64,
) -> Registry raise @moonsd.Refused {
  guard doc is Object(fields) else { raise Malformed("not a snapshot") }
  let revision = match fields.get("revision") {
    Some(Number(_, repr=Some(digits))) =>
      @string.parse_int64(digits[:]) catch {
        _ =>
          raise Malformed("not a snapshot: the revision is not a whole number")
      }
    Some(Number(value, repr=None)) => value.to_int64()
    _ => raise Malformed("not a snapshot")
  }
  guard fields.get("services") is Some(listed) else {
    raise Malformed("not a snapshot")
  }
  let services : Map[String, Array[@moonsd.Endpoint]] = @json.from_json(listed) catch {
    e => raise Malformed("not a snapshot: \{e}")
  }
  let out = Registry::new(now?)
  out.revision = revision
  for name, endpoints in services {
    let held : Map[String, Held] = Map([])
    for endpoint in endpoints {
      held[endpoint.id] = { endpoint, token: "restored", expires: None, }
    }
    out.services[name] = held
  }
  out
}

///|
/// Everything registered, as text `restore` reads.
///
/// The revision goes out as the digits it holds rather than as a double, so a register that
/// has numbered more changes than a double carries still comes back with the number it had.
pub fn Registry::snapshot(self : Registry) -> String {
  @moonjson.dumps(self.to_json())
}

///|
/// A registry holding what `snapshot` wrote. Restored entries have no lease to renew and do not
/// expire: whoever registered them registers again.
pub fn Registry::restore(
  text : StringView,
  now? : () -> Int64,
) -> Registry raise @moonsd.Refused {
  let doc = @moonjson.loads(text, flavor=@moonjson.strict) catch {
    e => raise Malformed("not a snapshot: " + e.message())
  }
  Registry::from_json(doc, now?)
}

///|
fn Registry::deadline(self : Registry, ttl : Int32) -> Int64? {
  self.now.map(clock => clock() + ttl.to_int64())
}

///|
pub impl @moonsd.Registrar for Registry with fn register(
  self,
  service,
  endpoint,
  ttl,
) {
  self.sweep()
  self.seq = self.seq + 1L
  let token = self.seq.to_string()
  let held = match self.services.get(service) {
    Some(held) => held
    None => {
      let held = Map([])
      self.services[service] = held
      held
    }
  }
  held[endpoint.id] = { endpoint, token, expires: self.deadline(ttl), }
  self.changed(service)
  { service, endpoint, ttl, token, }
}

///|
pub impl @moonsd.Registrar for Registry with fn renew(self, lease) {
  self.sweep()
  match self.services.get(lease.service) {
    Some(list) if list.get(lease.endpoint.id) is Some(held) &&
      held.token == lease.token => held.expires = self.deadline(lease.ttl)
    _ => raise @moonsd.Refused::Expired(lease)
  }
}

///|
pub impl @moonsd.Registrar for Registry with fn deregister(self, lease) {
  if self.services.get(lease.service) is Some(list) &&
    list.get(lease.endpoint.id) is Some(held) &&
    held.token == lease.token {
    list.remove(lease.endpoint.id)
    self.changed(lease.service)
  }
}

///|
pub impl @moonsd.Discovery for Registry with fn resolve(self, service) {
  self.sweep()
  self.update(service).endpoints
}

///|
pub impl @moonsd.Discovery for Registry with fn watch(self, service) {
  self.sweep()
  let follower : Follower = {
    registry: self,
    service,
    queue: @aqueue.Queue::Queue(kind=Unbounded),
  }
  ignore(follower.queue.try_put(self.update(service)))
  match self.followers.get(service) {
    Some(list) => list.push(follower)
    None => self.followers[service] = [follower]
  }
  follower
}

///|
pub extend Registry with @moonsd.Registrar::{register, renew, deregister}

///|
pub extend Registry with @moonsd.Discovery::{resolve, watch}

///|
priv struct Follower {
  registry : Registry
  service : String
  queue : @aqueue.Queue[@moonsd.Update]
}

///|
impl @moonsd.Watcher for Follower with fn next(self) {
  self.queue.get()
}

///|
impl @moonsd.Watcher for Follower with fn close(self) {
  if self.registry.followers.get(self.service) is Some(list) {
    self.registry.followers[self.service] = list.filter(one => {
      !physical_equal(one, self)
    })
  }
  self.queue.close()
}
