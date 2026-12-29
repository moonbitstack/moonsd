///|
/// What a blocking read can follow, in the words of Consul's own watch types.
pub(all) enum WatchKind {
  /// One key.
  Key(String)
  /// Every key under a prefix.
  KeyPrefix(String)
  /// The services in the catalog.
  Services
  /// The nodes in the catalog.
  Nodes
  /// The instances of a service with their health.
  Service(String, passing~ : Bool)
  /// The checks of a service.
  Checks(String)
  /// The checks in a state: `any`, `passing`, `warning` or `critical`.
  State(String)
  /// The events of a name.
  Event(String)
  /// The certificate authority's roots.
  ConnectRoots
  /// The leaf certificate of a service.
  ConnectLeaf(String)
  /// A service on this agent, by id. It blocks on a hash, not an index.
  AgentService(String)
}

///|
/// Official Consul blocking-query index transition rule:
/// - If `seen < last`, the server index rolled back (e.g. snapshot restore), so
///   reset to `0` to re-sync from scratch.
/// - If `seen == 0`, lift to `1` to avoid hot-looping on non-blocking zeros.
/// - Otherwise advance to `seen`.
pub fn next_wait_index(last : UInt64, seen : UInt64) -> UInt64 {
  if seen < last {
    0UL
  } else if seen == 0UL {
    1UL
  } else {
    seen
  }
}

///|
/// Maintain a monotonic logical revision across Consul Raft snapshot rollbacks.
pub fn monotonic_revision(prev : UInt64, seen : UInt64) -> UInt64 {
  if seen > prev {
    seen
  } else {
    prev + 1UL
  }
}

///|
fn watch_request(kind : WatchKind) -> (String, Array[(String, String)]) {
  match kind {
    Key(key) => ("/v1/kv/" + url_encode_path(key), [])
    KeyPrefix(prefix) =>
      ("/v1/kv/" + url_encode_path(prefix), [("recurse", "")])
    Services => ("/v1/catalog/services", [])
    Nodes => ("/v1/catalog/nodes", [])
    Service(name, passing~) =>
      (
        "/v1/health/service/" + url_encode(name),
        if passing {
          [("passing", "")]
        } else {
          []
        },
      )
    Checks(name) => ("/v1/health/checks/" + url_encode(name), [])
    State(state) => ("/v1/health/state/" + url_encode(state), [])
    Event(name) => ("/v1/event/list", [("name", name)])
    ConnectRoots => ("/v1/agent/connect/ca/roots", [])
    ConnectLeaf(name) => ("/v1/agent/connect/ca/leaf/" + url_encode(name), [])
    AgentService(id) => ("/v1/agent/service/" + url_encode(id), [])
  }
}

///|
/// One read of `kind`, as raw JSON, blocking as `options` says. `None` is a 404,
/// which is what a key answers until it exists. `@concurrency.watch` is the loop
/// around this.
pub async fn Client::poll(
  self : Client,
  kind : WatchKind,
  options~ : QueryOptions = default_query_options,
) -> (Json?, QueryMeta) raise Refused {
  let (path, extra) = watch_request(kind)
  self.do_get_found(path, options, extra)
}
