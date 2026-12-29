///|
/// The primary and passing weights of a service, used by DNS and prepared
/// queries. `passing` defaults to 1 and `warning` to 1 when unset.
pub(all) struct AgentWeights {
  passing : Int32?
  warning : Int32?
}

///|
/// A service registered on this agent. `id` defaults to `name` when empty; `tags`
/// and `meta` are free-form; `address` and `port` are where the instance listens
/// (when unset, the agent's address is used).
pub(all) struct AgentService {
  id : String
  service : String
  tags : Array[String]
  address : String?
  port : Int32?
  meta : Map[String, String]?
  ns : String?
  weights : AgentWeights?
}

///|
/// The body of `PUT /v1/agent/service/register`: a service plus at most one
/// inline check (`check`) or several (`checks`); `enable_tag_override` lets the
/// agent's tags be overridden by the catalog.
pub(all) struct AgentServiceRegistration {
  id : String?
  name : String
  tags : Array[String]?
  address : String?
  port : Int32?
  meta : Map[String, String]?
  ns : String?
  check : AgentServiceCheck?
  checks : Array[AgentServiceCheck]?
  enable_tag_override : Bool?
  weights : AgentWeights?
}

///|
/// A registration with nothing set but an empty name, to update the fields a
/// service needs.
pub let default_service_registration : AgentServiceRegistration = {
  id: None,
  name: "",
  tags: None,
  address: None,
  port: None,
  meta: None,
  ns: None,
  check: None,
  checks: None,
  enable_tag_override: None,
  weights: None,
}

///|
/// An `AgentWeights` as a JSON object.
fn agent_weights_to_json(w : AgentWeights) -> Json {
  let m = jobj()
  put_i32(m, "Passing", w.passing)
  put_i32(m, "Warning", w.warning)
  @json.to_json(m)
}

///|
/// An `AgentServiceRegistration` as its write body.
fn agent_service_registration_to_json(r : AgentServiceRegistration) -> Json {
  let m = jobj()
  put_str(m, "ID", r.id)
  put_str(m, "Name", Some(r.name))
  put_str_array(m, "Tags", r.tags)
  put_str(m, "Address", r.address)
  put_i32(m, "Port", r.port)
  match r.meta {
    Some(mm) => m["Meta"] = map_to_json(mm)
    None => ()
  }
  match r.check {
    Some(c) => m["Check"] = agent_service_check_to_json(c)
    None => ()
  }
  match r.checks {
    Some(cs) => {
      let arr : Array[Json] = []
      for c in cs {
        arr.push(agent_service_check_to_json(c))
      }
      m["Checks"] = @json.to_json(arr)
    }
    None => ()
  }
  put_bool(m, "EnableTagOverride", r.enable_tag_override)
  match r.weights {
    Some(w) => m["Weights"] = agent_weights_to_json(w)
    None => ()
  }
  @json.to_json(m)
}

///|
/// Register `reg` with this agent. A service with an inline TTL check starts
/// `critical`; follow with `check_pass` to make it healthy.
pub async fn Agent::service_register(
  self : Agent,
  reg : AgentServiceRegistration,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let body = @utf8.encode(
    @moonjson.dumps(agent_service_registration_to_json(reg)),
  )
  let (_, meta) = self.client.do_put(
    "/v1/agent/service/register",
    body,
    with_ns(options, reg.ns),
    [],
  )
  meta
}

///|
/// Deregister the service instance `id` from this agent.
pub async fn Agent::service_deregister(
  self : Agent,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/service/deregister/" + url_encode(id),
    b"",
    options,
    [],
  )
  meta
}

///|
/// The services registered with this agent, by id.
pub async fn Agent::services(
  self : Agent,
  options~ : QueryOptions = default_query_options,
) -> (Map[String, AgentService], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/services", options, [])
  let out : Map[String, AgentService] = Map([])
  guard json is Object(entries) else {
    raise Refused::Json("agent services: expected an object")
  }
  for id, value in entries {
    out[id] = agent_service_of(value)
  }
  (out, meta)
}

///|
/// Put the service instance `service_id` into maintenance mode, marking its
/// checks `maintenance` with `reason`.
pub async fn Agent::enable_service_maintenance(
  self : Agent,
  service_id : String,
  reason~ : String = "",
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let extra : Array[(String, String)] = [("enable", "true")]
  if reason != "" {
    extra.push(("reason", reason))
  }
  let (_, meta) = self.client.do_put(
    "/v1/agent/service/maintenance/" + url_encode(service_id),
    b"",
    options,
    extra,
  )
  meta
}

///|
/// Take the service instance `service_id` out of maintenance mode.
pub async fn Agent::disable_service_maintenance(
  self : Agent,
  service_id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/service/maintenance/" + url_encode(service_id),
    b"",
    options,
    [("enable", "false")],
  )
  meta
}
