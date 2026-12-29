// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Immutable, zero-I/O discovery backed by an in-memory map of service endpoints.
struct StaticDiscovery {
  services : Map[String, Array[@moonsd.Endpoint]]
  revision : Int64
}

///|
pub fn StaticDiscovery::of_list(
  service : String,
  endpoints : ArrayView[@moonsd.Endpoint],
  revision~ : Int64 = 1L,
) -> StaticDiscovery {
  let services : Map[String, Array[@moonsd.Endpoint]] = Map([])
  services[service] = endpoints.to_owned()
  { services, revision, }
}

///|
pub fn StaticDiscovery::of_map(
  services : Map[String, Array[@moonsd.Endpoint]],
  revision~ : Int64 = 1L,
) -> StaticDiscovery {
  let copy : Map[String, Array[@moonsd.Endpoint]] = Map([])
  for k, v in services {
    copy[k] = v.copy()
  }
  { services: copy, revision, }
}

///|
priv struct StaticWatcher {
  update : @moonsd.Update
  mut sent : Bool
  mut closed : Bool
}

///|
impl @moonsd.Watcher for StaticWatcher with fn next(self) {
  if self.closed {
    raise @moonsd.Refused::Malformed("static watcher closed")
  }
  if !self.sent {
    self.sent = true
    return self.update
  }
  raise @moonsd.Refused::Malformed("static discovery does not push updates")
}

///|
impl @moonsd.Watcher for StaticWatcher with fn close(self) {
  self.closed = true
}

///|
pub impl @moonsd.Discovery for StaticDiscovery with fn resolve(self, service) {
  match self.services.get(service) {
    Some(list) => list.copy()
    None => []
  }
}

///|
pub impl @moonsd.Discovery for StaticDiscovery with fn watch(self, service) {
  let endpoints = match self.services.get(service) {
    Some(list) => list.copy()
    None => []
  }
  let watcher : StaticWatcher = {
    update: { endpoints, revision: self.revision, },
    sent: false,
    closed: false,
  }
  watcher
}

///|
pub extend StaticDiscovery with @moonsd.Discovery::{resolve, watch}

///|
/// Composite discovery that queries `primary` first and falls back to `fallback` when `primary`
/// fails or returns an empty endpoint list.
struct CompositeDiscovery {
  primary : &@moonsd.Discovery
  fallback : &@moonsd.Discovery
}

///|
pub fn CompositeDiscovery::new(
  primary : &@moonsd.Discovery,
  fallback : &@moonsd.Discovery,
) -> CompositeDiscovery {
  { primary, fallback, }
}

///|
pub impl @moonsd.Discovery for CompositeDiscovery with fn resolve(self, service) {
  let first = self.primary.resolve(service) catch { _ => [] }
  if !first.is_empty() {
    return first
  }
  self.fallback.resolve(service)
}

///|
pub impl @moonsd.Discovery for CompositeDiscovery with fn watch(self, service) {
  self.primary.watch(service) catch {
    _ => self.fallback.watch(service)
  }
}

///|
pub extend CompositeDiscovery with @moonsd.Discovery::{resolve, watch}

///|
/// Multi-tenant namespace decorator prefixing every service name with `prefix`.
struct ScopedRegistrar {
  inner : &@moonsd.Registrar
  prefix : String
}

///|
pub fn ScopedRegistrar::new(
  inner : &@moonsd.Registrar,
  prefix : String,
) -> ScopedRegistrar {
  { inner, prefix, }
}

///|
fn ScopedRegistrar::scoped(self : ScopedRegistrar, service : String) -> String {
  if self.prefix == "" {
    service
  } else {
    self.prefix + service
  }
}

///|
pub impl @moonsd.Registrar for ScopedRegistrar with fn register(
  self,
  service,
  endpoint,
  ttl,
) {
  self.inner.register(self.scoped(service), endpoint, ttl)
}

///|
pub impl @moonsd.Registrar for ScopedRegistrar with fn renew(self, lease) {
  self.inner.renew(lease)
}

///|
pub impl @moonsd.Registrar for ScopedRegistrar with fn deregister(self, lease) {
  self.inner.deregister(lease)
}

///|
pub extend ScopedRegistrar with @moonsd.Registrar::{register, renew, deregister}
