// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Parsed gRPC-style target URI: `scheme://authority/endpoint?key=val&...`.
#derive(Eq, Debug)
pub(all) struct TargetUri {
  scheme : String
  authority : String
  endpoint : String
  params : Map[String, String]
}

///|
pub extend TargetUri with Eq::{equal, not_equal}

///|
pub extend TargetUri with Debug::{to_repr}

///|
/// Parse a target URI such as `static:///10.0.0.1:8080,10.0.0.2:8080?zone=a`,
/// `etcd://127.0.0.1:2379/api?subset=8`, or `memory:///greeter`.
pub fn TargetUri::parse(text : StringView) -> TargetUri raise @moonsd.Refused {
  guard text.find("://") is Some(sep) else {
    raise @moonsd.Refused::Malformed("missing scheme in " + text.to_owned())
  }
  let scheme = text[:sep].to_lower().to_owned()
  if scheme == "" {
    raise @moonsd.Refused::Malformed("empty scheme in " + text.to_owned())
  }
  let rest = text[sep + 3:]
  let (before_query, query) = match rest.find("?") {
    Some(q) => (rest[:q], Some(rest[q + 1:]))
    None => (rest, None)
  }
  let (authority, endpoint) = match before_query.find("/") {
    Some(slash) =>
      (before_query[:slash].to_owned(), before_query[slash + 1:].to_owned())
    None => (before_query.to_owned(), "")
  }
  let params : Map[String, String] = Map([])
  if query is Some(q) && q != "" {
    for pair in q.split("&") {
      if pair == "" {
        continue
      }
      match pair.find("=") {
        Some(eq) => {
          let k = pair[:eq].to_owned()
          let v = pair[eq + 1:].to_owned()
          if k != "" {
            params[k] = v
          }
        }
        None => params[pair.to_owned()] = "true"
      }
    }
  }
  { scheme, authority, endpoint, params, }
}

///|
/// Open factory trait for building a `&@moonsd.Discovery` from a parsed `TargetUri`.
/// Implement this for custom schemes (e.g. `k8s://`, `nacos://`, `dns://`) and register
/// it with a `SchemeRegistry`.
pub(open) trait ResolverFactory {
  fn build(Self, TargetUri) -> &@moonsd.Discovery raise @moonsd.Refused
}

///|
/// Explicit, non-global registry mapping URI schemes to `ResolverFactory` implementations.
struct SchemeRegistry {
  factories : Map[String, &ResolverFactory]
}

///|
pub fn SchemeRegistry::new() -> SchemeRegistry {
  { factories: Map([]), }
}

///|
/// Register a factory under `scheme` (normalized to lowercase).
pub fn SchemeRegistry::register(
  self : SchemeRegistry,
  scheme : String,
  factory : &ResolverFactory,
) -> Unit {
  self.factories[scheme.to_lower()] = factory
}

///|
/// Return true when a factory is registered for `scheme`.
pub fn SchemeRegistry::has(self : SchemeRegistry, scheme : StringView) -> Bool {
  self.factories.contains(scheme.to_lower().to_owned())
}

///|
/// Parse `raw` as a `TargetUri` and dispatch to its registered `ResolverFactory`.
pub fn SchemeRegistry::resolve_uri(
  self : SchemeRegistry,
  raw : StringView,
) -> &@moonsd.Discovery raise @moonsd.Refused {
  let uri = TargetUri::parse(raw)
  match self.factories.get(uri.scheme) {
    Some(factory) => factory.build(uri)
    None => raise @moonsd.Refused::Malformed("unknown scheme: " + uri.scheme)
  }
}

///|
/// Built-in factory for `static:///host1:port1,host2:port2` URIs.
pub(all) struct StaticFactory(Unit)

///|
pub fn StaticFactory::new() -> StaticFactory {
  StaticFactory(())
}

///|
pub impl ResolverFactory for StaticFactory with fn build(_self, uri) {
  let endpoints : Array[@moonsd.Endpoint] = []
  let source = if uri.endpoint != "" { uri.endpoint } else { uri.authority }
  if source != "" {
    for part in source.split(",") {
      let trimmed = part.trim()
      if trimmed != "" {
        let ep = @moonsd.Endpoint::parse(trimmed)
        endpoints.push(ep)
      }
    }
  }
  let service = uri.params.get("service").unwrap_or("default")
  let disc = StaticDiscovery::of_list(service, endpoints)
  disc
}

///|
/// Return a `SchemeRegistry` pre-loaded with the built-in `static` scheme factory.
pub fn default_schemes() -> SchemeRegistry {
  let reg = SchemeRegistry::new()
  reg.register("static", StaticFactory::new())
  reg
}
