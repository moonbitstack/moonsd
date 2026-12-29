///|
/// A handle to the Agent API: register and deregister services and checks on
/// this agent, keep TTL checks alive, read the agent's own state, and manage
/// cluster membership and maintenance mode.
pub struct Agent {
  client : Client
}

///|
/// A cluster member as seen by the agent's gossip layer: its `name`, `addr`,
/// `port`, `status`, and the `tags` it gossips (including `role`, `dc`, `vsn`).
pub(all) struct AgentMember {
  name : String
  addr : String
  port : Int32
  tags : Map[String, String]?
  status : String?
}

///|
/// The agent's own state: its `config`, its `agent_member` record, and `stats`.
pub(all) struct AgentSelf {
  config : Json
  agent_member : AgentMember
  stats : Json
}

///|
/// `options` with the namespace a registration record names, unless the call
/// already named one. Consul takes the namespace from the query, and refuses a
/// body carrying it, so the record's namespace never reaches the body.
fn with_ns(options : WriteOptions, ns : String?) -> WriteOptions {
  match ns {
    Some(n) =>
      match options.ns {
        Some(_) => options
        None => { ..options, ns: Some(n), }
      }
    None => options
  }
}

///|
/// An `AgentMember` from its JSON object.
fn agent_member_of(j : Json) -> AgentMember {
  let m = json_map(j)
  {
    name: jstr(m, "Name"),
    addr: jstr(m, "Addr"),
    port: ji32(m, "Port"),
    tags: jmap_opt(m, "Tags"),
    status: jstr_opt(m, "Status"),
  }
}

///|
/// An `AgentSelf` from its JSON object.
fn agent_self_of(j : Json) -> AgentSelf {
  let m = json_map(j)
  let mem_rec = agent_member_of(
    match m.get("Member") {
      Some(x) => x
      None => @json.to_json(jobj())
    },
  )
  {
    config: match m.get("Config") {
      Some(c) => c
      None => @json.to_json(jobj())
    },
    agent_member: mem_rec,
    stats: match m.get("Stats") {
      Some(s) => s
      None => @json.to_json(jobj())
    },
  }
}

///|
/// The agent's own configuration, member record and runtime stats.
pub async fn Agent::self(
  self : Agent,
  options~ : QueryOptions = default_query_options,
) -> (AgentSelf, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/self", options, [])
  (agent_self_of(json), meta)
}

///|
/// The cluster members this agent gossips with. `options.filter` (a
/// go-compatible tag expression) narrows the returned set.
pub async fn Agent::members(
  self : Agent,
  options~ : QueryOptions = default_query_options,
) -> (Array[AgentMember], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/members", options, [])
  let out : Array[AgentMember] = []
  for item in json_array(json) {
    out.push(agent_member_of(item))
  }
  (out, meta)
}

///|
/// Like `members`, but `filter` is required rather than optional.
pub async fn Agent::members_with_filter(
  self : Agent,
  filter : String,
  options~ : QueryOptions = default_query_options,
) -> (Array[AgentMember], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/members", options, [
    ("filter", filter),
  ])
  let out : Array[AgentMember] = []
  for item in json_array(json) {
    out.push(agent_member_of(item))
  }
  (out, meta)
}

///|
/// Ask the agent at `address` to join the cluster; `wan` joins over the WAN
/// gossip pool rather than the LAN pool.
pub async fn Agent::join(
  self : Agent,
  address : String,
  wan~ : Bool = false,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let extra : Array[(String, String)] = []
  if wan {
    extra.push(("wan", "1"))
  }
  let (_, meta) = self.client.do_put(
    "/v1/agent/join/" + url_encode(address),
    b"",
    options,
    extra,
  )
  meta
}

///|
/// Ask this agent to leave the cluster gracefully.
pub async fn Agent::leave(
  self : Agent,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put("/v1/agent/leave", b"", options, [])
  meta
}

///|
/// Force a `node` out of the cluster without its cooperation.
pub async fn Agent::force_leave(
  self : Agent,
  node : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/force-leave/" + url_encode(node),
    b"",
    options,
    [],
  )
  meta
}

///|
/// Put the whole node into maintenance mode.
pub async fn Agent::enable_node_maintenance(
  self : Agent,
  reason~ : String = "",
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let extra : Array[(String, String)] = [("enable", "true")]
  if reason != "" {
    extra.push(("reason", reason))
  }
  let (_, meta) = self.client.do_put(
    "/v1/agent/node/maintenance", b"", options, extra,
  )
  meta
}

///|
/// Take the node out of maintenance mode.
pub async fn Agent::disable_node_maintenance(
  self : Agent,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/node/maintenance",
    b"",
    options,
    [("enable", "false")],
  )
  meta
}

///|
/// Replace the agent's ACL token (used when the local token must change without
/// restarting the agent).
pub async fn Agent::update_acl_token(
  self : Agent,
  token : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let m = jobj()
  put_str(m, "Token", Some(token))
  let body = @utf8.encode(@moonjson.dumps(Json::object(m)))
  let (_, meta) = self.client.do_put(
    "/v1/agent/token/acl_token",
    body,
    options,
    [],
  )
  meta
}

///|
/// The roots this agent's Connect CA trusts, with the blocking-query metadata
/// that lets a caller wait for a CA rotation.
pub async fn Agent::connect_roots(
  self : Agent,
  options~ : QueryOptions = default_query_options,
) -> (CARoots, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/connect/ca/roots", options, [])
  (caroots_of(json), meta)
}

///|
/// Issue a leaf certificate for the service instance `service_id`.
pub async fn Agent::connect_leaf(
  self : Agent,
  service_id : String,
  options~ : QueryOptions = default_query_options,
) -> (LeafCert, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/agent/connect/ca/leaf/" + url_encode(service_id),
    options,
    [],
  )
  (leaf_cert_of(json), meta)
}

///|
/// Ask the agent whether the client certificate described by `params` may open
/// a connection to `params.target`, by the intentions in place.
pub async fn Agent::connect_authorize(
  self : Agent,
  params : AgentAuthorizeParams,
  options~ : WriteOptions = default_write_options,
) -> (AgentAuthorize, WriteMeta) raise Refused {
  let body = @utf8.encode(
    @moonjson.dumps(agent_authorize_params_to_json(params)),
  )
  let (json, meta) = self.client.do_post(
    "/v1/agent/connect/authorize",
    body,
    options,
    [],
  )
  (agent_authorize_of(json), meta)
}
