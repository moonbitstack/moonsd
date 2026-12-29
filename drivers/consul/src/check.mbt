///|
/// A health check registered alongside a service or on its own. One of `ttl`,
/// `interval`+`script`/`http`/`tcp`/`grpc`, or `alias_*` selects the check
/// kind; `deregister_critical_service_after` lets a failing check auto-remove
/// its service.
pub(all) struct AgentServiceCheck {
  id : String?
  name : String?
  notes : String?
  service_id : String?
  status : String?
  ttl : String?
  interval : String?
  timeout : String?
  http : String?
  tls_skip_verify : Bool?
  http_method : String?
  tcp : String?
  grpc : String?
  grpc_use_tls : Bool?
  header : Map[String, Array[String]]?
  deregister_critical_service_after : String?
  alias_node : String?
  alias_service : String?
  success_before_passing : Int32?
  failures_before_critical : Int32?
}

///|
/// A check with nothing set, to update the fields a check needs.
pub let default_service_check : AgentServiceCheck = {
  id: None,
  name: None,
  notes: None,
  service_id: None,
  status: None,
  ttl: None,
  interval: None,
  timeout: None,
  http: None,
  tls_skip_verify: None,
  http_method: None,
  tcp: None,
  grpc: None,
  grpc_use_tls: None,
  header: None,
  deregister_critical_service_after: None,
  alias_node: None,
  alias_service: None,
  success_before_passing: None,
  failures_before_critical: None,
}

///|
/// The body of `PUT /v1/agent/check/register`: the identity fields plus the
/// check definition folded in as `definition`.
pub(all) struct AgentCheckRegistration {
  id : String?
  name : String
  notes : String?
  service_id : String?
  ns : String?
  status : String?
  definition : AgentServiceCheck
}

///|
/// A check as reported by `self` and the check endpoints: its id, name, current
/// `status` (`passing`, `warning`, `critical`), `output`, and the service it
/// guards.
pub(all) struct AgentCheck {
  id : String
  name : String?
  status : String?
  notes : String?
  output : String?
  service_id : String?
  service_name : String?
  ns : String?
}

///|
/// The body of `PUT /v1/agent/check/update`: set a TTL check's `status` and
/// `output` without sending a fresh TTL.
pub(all) struct AgentCheckUpdate {
  check_id : String
  status : String
  output : String?
}

///|
/// A `Map[String, Array[String]]` (check headers) as a JSON object.
fn headers_to_json(h : Map[String, Array[String]]) -> Json {
  let out : Map[String, Json] = Map([])
  for k, v in h {
    let arr : Array[Json] = []
    for s in v {
      arr.push(@json.to_json(s))
    }
    out[k] = @json.to_json(arr)
  }
  @json.to_json(out)
}

///|
/// An `AgentServiceCheck` as a JSON object.
fn agent_service_check_to_json(c : AgentServiceCheck) -> Json {
  let m = jobj()
  put_str(m, "CheckID", c.id)
  put_str(m, "Name", c.name)
  put_str(m, "Notes", c.notes)
  put_str(m, "ServiceID", c.service_id)
  put_str(m, "Status", c.status)
  put_str(m, "TTL", c.ttl)
  put_str(m, "Interval", c.interval)
  put_str(m, "Timeout", c.timeout)
  put_str(m, "HTTP", c.http)
  put_bool(m, "TLSSkipVerify", c.tls_skip_verify)
  put_str(m, "Method", c.http_method)
  put_str(m, "TCP", c.tcp)
  put_str(m, "GRPC", c.grpc)
  put_bool(m, "GRPCUseTLS", c.grpc_use_tls)
  match c.header {
    Some(h) => m["Header"] = headers_to_json(h)
    None => ()
  }
  put_str(
    m,
    "DeregisterCriticalServiceAfter",
    c.deregister_critical_service_after,
  )
  put_str(m, "AliasNode", c.alias_node)
  put_str(m, "AliasService", c.alias_service)
  put_i32(m, "SuccessBeforePassing", c.success_before_passing)
  put_i32(m, "FailuresBeforeCritical", c.failures_before_critical)
  @json.to_json(m)
}

///|
/// An `AgentCheckRegistration` as its write body (the definition folded in).
/// The definition's own `CheckID` is dropped: the registration's `ID` is the
/// one the agent reads.
fn agent_check_registration_to_json(r : AgentCheckRegistration) -> Json {
  let m = jobj()
  for key, value in json_map(agent_service_check_to_json(r.definition)) {
    if key != "CheckID" {
      m[key] = value
    }
  }
  put_str(m, "ID", r.id)
  put_str(m, "Name", Some(r.name))
  put_str(m, "Notes", r.notes)
  put_str(m, "ServiceID", r.service_id)
  put_str(m, "Status", r.status)
  @json.to_json(m)
}

///|
/// Register `reg` (a check, optionally bound to a service by id) with this
/// agent.
pub async fn Agent::check_register(
  self : Agent,
  reg : AgentCheckRegistration,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let body = @utf8.encode(
    @moonjson.dumps(agent_check_registration_to_json(reg)),
  )
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/register",
    body,
    with_ns(options, reg.ns),
    [],
  )
  meta
}

///|
/// Deregister the check `check_id` from this agent.
pub async fn Agent::check_deregister(
  self : Agent,
  check_id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/deregister/" + url_encode(check_id),
    b"",
    options,
    [],
  )
  meta
}

///|
/// Mark the TTL/http/tcp/grpc check `check_id` passing; the keep-alive that
/// renews a service's lease.
pub async fn Agent::check_pass(
  self : Agent,
  check_id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/pass/" + url_encode(check_id),
    b"",
    options,
    [],
  )
  meta
}

///|
/// Mark the check `check_id` failing.
pub async fn Agent::check_fail(
  self : Agent,
  check_id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/fail/" + url_encode(check_id),
    b"",
    options,
    [],
  )
  meta
}

///|
/// Mark the check `check_id` warning, optionally recording a human-readable
/// `note`.
pub async fn Agent::check_warn(
  self : Agent,
  check_id : String,
  note~ : String = "",
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let extra : Array[(String, String)] = []
  if note != "" {
    extra.push(("note", note))
  }
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/warn/" + url_encode(check_id),
    b"",
    options,
    extra,
  )
  meta
}

///|
/// Set a TTL check's `status` and `output` without resetting its TTL clock.
pub async fn Agent::check_update(
  self : Agent,
  update : AgentCheckUpdate,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let m = jobj()
  put_str(m, "Status", Some(update.status))
  put_str(m, "Output", update.output)
  let body = @utf8.encode(@moonjson.dumps(@json.to_json(m)))
  let (_, meta) = self.client.do_put(
    "/v1/agent/check/update/" + url_encode(update.check_id),
    body,
    options,
    [],
  )
  meta
}

///|
/// The checks registered with this agent, by id.
pub async fn Agent::checks(
  self : Agent,
  options~ : QueryOptions = default_query_options,
) -> (Map[String, HealthCheck], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/agent/checks", options, [])
  let out : Map[String, HealthCheck] = Map([])
  guard json is Object(entries) else {
    raise Refused::Json("agent checks: expected an object")
  }
  for id, value in entries {
    out[id] = health_check_of(value)
  }
  (out, meta)
}
