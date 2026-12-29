///|
/// A handle to the Config Entries API: typed, centrally-stored configuration
/// objects (service defaults, routers, splitters, resolvers, mesh-wide
/// settings, gateways, and raw escape-hatch entries) that Consul serves to the
/// data plane.
pub struct ConfigEntries {
  client : Client
}

///|
/// A config entry. Each variant carries the typed entry for one `kind`; a read
/// returns the variant for the stored `kind`, and unknown kinds round-trip
/// losslessly through `RawEntry`.
pub(all) enum ConfigEntry {
  ServiceDefault(ServiceDefaultConfigEntry)
  ServiceRouter(ServiceRouterConfigEntry)
  ServiceSplitter(ServiceSplitterConfigEntry)
  ServiceResolver(ServiceResolverConfigEntry)
  Mesh(MeshConfigEntry)
  IngressGateway(IngressGatewayConfigEntry)
  TerminatingGateway(TerminatingGatewayConfigEntry)
  RawEntry(kind~ : String, name~ : String, body~ : Json)
}

///|
/// Default protocol, mesh and per-service settings.
pub(all) struct ServiceDefaultConfigEntry {
  name : String
  ns : String?
  partition : String?
  protocol : String?
  mesh_gateway : ServiceMeshGateway?
}

///|
/// A service's mesh-gateway mode.
pub(all) struct ServiceMeshGateway {
  mode : String?
}

///|
/// Mesh-wide configuration.
pub(all) struct MeshConfigEntry {
  name : String
  partition : String?
  transparent_proxy : MeshTransparentProxy?
}

///|
/// Transparent-proxy settings for the mesh.
pub(all) struct MeshTransparentProxy {
  mode : String?
}

///|
/// The `Kind` string for a config entry.
fn config_entry_kind(entry : ConfigEntry) -> String {
  match entry {
    ServiceDefault(_) => "service-defaults"
    ServiceRouter(_) => "service-router"
    ServiceSplitter(_) => "service-splitter"
    ServiceResolver(_) => "service-resolver"
    Mesh(_) => "mesh"
    IngressGateway(_) => "ingress-gateway"
    TerminatingGateway(_) => "terminating-gateway"
    RawEntry(kind~, ..) => kind
  }
}

///|
/// A `ServiceMeshGateway` as a JSON object.
fn mesh_gateway_to_json(g : ServiceMeshGateway) -> Json {
  let m = jobj()
  put_str(m, "Mode", g.mode)
  @json.to_json(m)
}

///|
/// A `ServiceMeshGateway` from a JSON object.
fn mesh_gateway_of(j : Json) -> ServiceMeshGateway {
  { mode: jstr_opt(json_map(j), "Mode"), }
}

///|
/// A `ServiceDefaultConfigEntry` as a JSON object.
fn default_entry_to_json(e : ServiceDefaultConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("service-defaults")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  put_str(m, "Protocol", e.protocol)
  match e.mesh_gateway {
    Some(g) => m["MeshGateway"] = mesh_gateway_to_json(g)
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `ServiceDefaultConfigEntry` from a JSON object.
fn default_entry_of(m : Map[String, Json]) -> ServiceDefaultConfigEntry {
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    protocol: jstr_opt(m, "Protocol"),
    mesh_gateway: match m.get("MeshGateway") {
      Some(g) => if g is Object(_) { Some(mesh_gateway_of(g)) } else { None }
      None => None
    },
  }
}

///|
/// A `MeshConfigEntry` as a JSON object.
fn mesh_entry_to_json(e : MeshConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("mesh")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Partition", e.partition)
  match e.transparent_proxy {
    Some(t) => {
      let tm = jobj()
      put_str(tm, "Mode", t.mode)
      m["TransparentProxy"] = @json.to_json(tm)
    }
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `MeshConfigEntry` from a JSON object.
fn mesh_entry_of(m : Map[String, Json]) -> MeshConfigEntry {
  {
    name: jstr(m, "Name"),
    partition: jstr_opt(m, "Partition"),
    transparent_proxy: match m.get("TransparentProxy") {
      Some(t) =>
        if t is Object(tm) {
          Some({ mode: jstr_opt(tm, "Mode"), })
        } else {
          None
        }
      None => None
    },
  }
}

///|
/// A `ConfigEntry` as its write body (with its `Kind`).
fn config_entry_to_json(entry : ConfigEntry) -> Json {
  match entry {
    ServiceDefault(e) => default_entry_to_json(e)
    ServiceRouter(e) => router_entry_to_json(e)
    ServiceSplitter(e) => splitter_entry_to_json(e)
    ServiceResolver(e) => resolver_entry_to_json(e)
    Mesh(e) => mesh_entry_to_json(e)
    IngressGateway(e) => ingress_gateway_to_json(e)
    TerminatingGateway(e) => terminating_gateway_to_json(e)
    RawEntry(kind~, name~, body~) => {
      let m = json_map(body)
      m["Kind"] = @json.to_json(kind)
      m["Name"] = @json.to_json(name)
      @json.to_json(m)
    }
  }
}

///|
/// A `ConfigEntry` from its JSON object, dispatched on `Kind`.
fn config_entry_of(j : Json) -> ConfigEntry {
  let m = json_map(j)
  let kind = jstr(m, "Kind")
  match kind {
    "service-defaults" => ServiceDefault(default_entry_of(m))
    "service-router" => ServiceRouter(router_entry_of(m))
    "service-splitter" => ServiceSplitter(splitter_entry_of(m))
    "service-resolver" => ServiceResolver(resolver_entry_of(m))
    "mesh" => Mesh(mesh_entry_of(m))
    "ingress-gateway" => IngressGateway(ingress_gateway_of(m))
    "terminating-gateway" => TerminatingGateway(terminating_gateway_of(m))
    "" => ServiceDefault(default_entry_of(m))
    _ => RawEntry(kind~, name=jstr(m, "Name"), body=j)
  }
}

///|
/// Read one config entry by `kind` and `name`.
pub async fn ConfigEntries::get(
  self : ConfigEntries,
  kind : String,
  name : String,
  options~ : QueryOptions = default_query_options,
) -> (ConfigEntry, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/config/" + url_encode(kind) + "/" + url_encode(name),
    options,
    [],
  )
  (config_entry_of(json), meta)
}

///|
/// List the config entries of `kind`.
pub async fn ConfigEntries::list(
  self : ConfigEntries,
  kind : String,
  options~ : QueryOptions = default_query_options,
) -> (Array[ConfigEntry], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/config/" + url_encode(kind),
    options,
    [],
  ) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ConfigEntry] = []
  for item in json_array(json) {
    out.push(config_entry_of(item))
  }
  (out, meta)
}

///|
/// Write `entry`; the wrapped entry carries its own kind and name.
pub async fn ConfigEntries::set(
  self : ConfigEntries,
  entry : ConfigEntry,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let _ = config_entry_kind(entry)
  let body = @utf8.encode(@moonjson.dumps(config_entry_to_json(entry)))
  let (_, meta) = self.client.do_put("/v1/config", body, options, [])
  meta
}

///|
/// Delete the config entry of `kind` and `name`.
pub async fn ConfigEntries::delete(
  self : ConfigEntries,
  kind : String,
  name : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/config/" + url_encode(kind) + "/" + url_encode(name),
    options,
    [],
  )
  meta
}
