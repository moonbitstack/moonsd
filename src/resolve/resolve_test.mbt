// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
struct CustomK8sFactory {}

///|
impl @resolve.ResolverFactory for CustomK8sFactory with fn build(_self, uri) {
  let ep = @moonsd.Endpoint::new(uri.authority, 8443, id=uri.endpoint)
  @resolve.StaticDiscovery::of_list(uri.endpoint, [ep])
}

///|
async test "StaticDiscovery serves resolve and initial watch snapshot" {
  let e1 = @moonsd.Endpoint::new("10.0.0.1", 8080)
  let disc = @resolve.StaticDiscovery::of_list("api", [e1])
  assert_eq(disc.resolve("api"), [e1])
  assert_eq(disc.resolve("missing"), [])
  let w = disc.watch("api")
  defer w.close()
  assert_eq(w.next().endpoints, [e1])
}

///|
async test "CompositeDiscovery falls back and ScopedRegistrar isolates prefixes" {
  let e1 = @moonsd.Endpoint::new("10.0.0.1", 8080)
  let primary = @memory.Registry::new()
  let fallback = @resolve.StaticDiscovery::of_list("api", [e1])
  let comp = @resolve.CompositeDiscovery::new(primary, fallback)
  assert_eq(comp.resolve("api"), [e1])
  let e2 = @moonsd.Endpoint::new("10.0.0.2", 8080)
  let _ = primary.register("api", e2, 5000)
  assert_eq(comp.resolve("api"), [e2])
  let prod = @resolve.ScopedRegistrar::new(primary, "prod/")
  let stage = @resolve.ScopedRegistrar::new(primary, "stage/")
  let _ = prod.register("db", e1, 5000)
  let _ = stage.register("db", e2, 5000)
  assert_eq(primary.resolve("prod/db"), [e1])
  assert_eq(primary.resolve("stage/db"), [e2])
  assert_eq(primary.resolve("db"), [])
}

///|
async test "TargetUri parses and SchemeRegistry dispatches custom ResolverFactory" {
  let uri = @resolve.TargetUri::parse(
    "etcd://127.0.0.1:2379/greeter?zone=a&subset=8",
  )
  assert_eq(uri.scheme, "etcd")
  assert_eq(uri.authority, "127.0.0.1:2379")
  assert_eq(uri.endpoint, "greeter")
  assert_eq(uri.params.get("zone"), Some("a"))
  assert_eq(uri.params.get("subset"), Some("8"))
  let schemes = @resolve.default_schemes()
  let static_disc = schemes.resolve_uri(
    "static:///10.0.0.1:8080,10.0.0.2:8080?service=web",
  )
  assert_eq(static_disc.resolve("web").length(), 2)
  let k8s : CustomK8sFactory = CustomK8sFactory::{ }
  schemes.register("k8s", k8s)
  assert_true(schemes.has("k8s"))
  let k8s_disc = schemes.resolve_uri("k8s://cluster.local/orders")
  assert_eq(k8s_disc.resolve("orders")[0].host, "cluster.local")
}
