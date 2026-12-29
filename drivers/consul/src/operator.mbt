///|
/// A handle to the Operator API: Raft peer configuration and leadership
/// transfer, Autopilot health and configuration, and Gossip keyring rotation.
pub struct Operator {
  client : Client
}

///|
/// One server in the Raft cluster configuration.
pub(all) struct RaftServer {
  id : String
  node : String
  address : String
  leader : Bool
  protocol_version : String
  voter : Bool
}

///|
/// The current Raft configuration returned by `/v1/operator/raft/configuration`.
pub(all) struct RaftConfiguration {
  servers : Array[RaftServer]
  index : UInt64
}

///|
/// Cluster Autopilot configuration.
pub(all) struct AutopilotConfiguration {
  cleanup_dead_servers : Bool
  last_contact_threshold : String
  max_trailing_logs : UInt64
  min_quorum : UInt32
  server_stabilization_time : String
  redundancy_zone_tag : String
  disable_upgrade_migration : Bool
  upgrade_version_tag : String
  create_index : UInt64
  modify_index : UInt64
}

///|
/// Health of one server as evaluated by Autopilot.
pub(all) struct AutopilotServerHealth {
  id : String
  name : String
  address : String
  serf_status : String
  version : String
  leader : Bool
  last_contact : String
  last_term : UInt64
  last_index : UInt64
  healthy : Bool
  voter : Bool
  stable_since : String
}

///|
/// Reply from `/v1/operator/autopilot/health`.
pub(all) struct OperatorHealthReply {
  healthy : Bool
  failure_tolerance : Int32
  servers : Array[AutopilotServerHealth]
}

///|
/// One datacenter/pool entry in `/v1/operator/keyring`.
pub(all) struct KeyringResponse {
  wan : Bool
  datacenter : String
  segment : String
  keys : Map[String, Int32]
  num_nodes : Int32
}

///|
fn raft_server_of(j : Json) -> RaftServer {
  let m = json_map(j)
  {
    id: jstr(m, "ID"),
    node: jstr(m, "Node"),
    address: jstr(m, "Address"),
    leader: jbool(m, "Leader"),
    protocol_version: jstr(m, "ProtocolVersion"),
    voter: jbool(m, "Voter"),
  }
}

///|
fn raft_config_of(j : Json) -> RaftConfiguration {
  let m = json_map(j)
  let servers : Array[RaftServer] = []
  for item in jarray(m, "Servers") {
    servers.push(raft_server_of(item))
  }
  { servers, index: ju64(m, "Index"), }
}

///|
fn autopilot_config_of(j : Json) -> AutopilotConfiguration {
  let m = json_map(j)
  {
    cleanup_dead_servers: jbool(m, "CleanupDeadServers"),
    last_contact_threshold: jstr(m, "LastContactThreshold"),
    max_trailing_logs: ju64(m, "MaxTrailingLogs"),
    min_quorum: ji32(m, "MinQuorum").reinterpret_as_uint(),
    server_stabilization_time: jstr(m, "ServerStabilizationTime"),
    redundancy_zone_tag: jstr(m, "RedundancyZoneTag"),
    disable_upgrade_migration: jbool(m, "DisableUpgradeMigration"),
    upgrade_version_tag: jstr(m, "UpgradeVersionTag"),
    create_index: ju64(m, "CreateIndex"),
    modify_index: ju64(m, "ModifyIndex"),
  }
}

///|
fn autopilot_config_to_json(c : AutopilotConfiguration) -> Json {
  let m = jobj()
  m["CleanupDeadServers"] = @json.to_json(c.cleanup_dead_servers)
  put_str(m, "LastContactThreshold", Some(c.last_contact_threshold))
  put_u64(m, "MaxTrailingLogs", Some(c.max_trailing_logs))
  put_i32(m, "MinQuorum", Some(c.min_quorum.reinterpret_as_int()))
  put_str(m, "ServerStabilizationTime", Some(c.server_stabilization_time))
  put_str(m, "RedundancyZoneTag", Some(c.redundancy_zone_tag))
  m["DisableUpgradeMigration"] = @json.to_json(c.disable_upgrade_migration)
  put_str(m, "UpgradeVersionTag", Some(c.upgrade_version_tag))
  @json.to_json(m)
}

///|
fn autopilot_health_of(j : Json) -> OperatorHealthReply {
  let m = json_map(j)
  let servers : Array[AutopilotServerHealth] = []
  for item in jarray(m, "Servers") {
    let sm = json_map(item)
    servers.push({
      id: jstr(sm, "ID"),
      name: jstr(sm, "Name"),
      address: jstr(sm, "Address"),
      serf_status: jstr(sm, "SerfStatus"),
      version: jstr(sm, "Version"),
      leader: jbool(sm, "Leader"),
      last_contact: jstr(sm, "LastContact"),
      last_term: ju64(sm, "LastTerm"),
      last_index: ju64(sm, "LastIndex"),
      healthy: jbool(sm, "Healthy"),
      voter: jbool(sm, "Voter"),
      stable_since: jstr(sm, "StableSince"),
    })
  }
  {
    healthy: jbool(m, "Healthy"),
    failure_tolerance: ji32(m, "FailureTolerance"),
    servers,
  }
}

///|
fn keyring_of(j : Json) -> KeyringResponse {
  let m = json_map(j)
  let keys : Map[String, Int32] = Map([])
  match m.get("Keys") {
    Some(Object(o)) =>
      for k, v in o {
        if v is Number(n, ..) {
          keys[k] = n.to_int()
        }
      }
    _ => ()
  }
  {
    wan: jbool(m, "WAN"),
    datacenter: jstr(m, "Datacenter"),
    segment: jstr(m, "Segment"),
    keys,
    num_nodes: ji32(m, "NumNodes"),
  }
}

///|
/// Read the current Raft server configuration.
pub async fn Operator::raft_get_configuration(
  self : Operator,
  options~ : QueryOptions = default_query_options,
) -> (RaftConfiguration, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/operator/raft/configuration",
    options,
    [],
  )
  (raft_config_of(json), meta)
}

///|
/// Remove a Raft peer by network `address` (`host:port`).
pub async fn Operator::raft_remove_peer_by_address(
  self : Operator,
  address : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete("/v1/operator/raft/peer", options, [
    ("address", address),
  ])
  meta
}

///|
/// Remove a Raft peer by server `id`.
pub async fn Operator::raft_remove_peer_by_id(
  self : Operator,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete("/v1/operator/raft/peer", options, [
    ("id", id),
  ])
  meta
}

///|
/// Transfer Raft leadership to another voter (or `id` when specified).
pub async fn Operator::raft_transfer_leader(
  self : Operator,
  id~ : String = "",
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let extra : Array[(String, String)] = []
  if id != "" {
    extra.push(("id", id))
  }
  let (_, meta) = self.client.do_post(
    "/v1/operator/raft/transfer-leader", b"", options, extra,
  )
  meta
}

///|
/// Read the cluster Autopilot configuration.
pub async fn Operator::autopilot_get_configuration(
  self : Operator,
  options~ : QueryOptions = default_query_options,
) -> (AutopilotConfiguration, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/operator/autopilot/configuration",
    options,
    [],
  )
  (autopilot_config_of(json), meta)
}

///|
/// Replace the cluster Autopilot configuration.
pub async fn Operator::autopilot_set_configuration(
  self : Operator,
  config : AutopilotConfiguration,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let body = @utf8.encode(@moonjson.dumps(autopilot_config_to_json(config)))
  let (_, meta) = self.client.do_put(
    "/v1/operator/autopilot/configuration",
    body,
    options,
    [],
  )
  meta
}

///|
/// Read the cluster Autopilot server health and failure tolerance.
pub async fn Operator::autopilot_server_health(
  self : Operator,
  options~ : QueryOptions = default_query_options,
) -> (OperatorHealthReply, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/operator/autopilot/health",
    options,
    [],
  )
  (autopilot_health_of(json), meta)
}

///|
/// List the Gossip encryption keys installed across the cluster.
pub async fn Operator::keyring_list(
  self : Operator,
  options~ : QueryOptions = default_query_options,
) -> (Array[KeyringResponse], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/operator/keyring", options, [])
  let out : Array[KeyringResponse] = []
  for item in json_array(json) {
    out.push(keyring_of(item))
  }
  (out, meta)
}

///|
/// Install a new Gossip encryption `key`.
pub async fn Operator::keyring_install(
  self : Operator,
  key : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let m = jobj()
  put_str(m, "Key", Some(key))
  let body = @utf8.encode(@moonjson.dumps(@json.to_json(m)))
  let (_, meta) = self.client.do_post("/v1/operator/keyring", body, options, [])
  meta
}

///|
/// Change the primary Gossip encryption key to an already installed `key`.
pub async fn Operator::keyring_use(
  self : Operator,
  key : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let m = jobj()
  put_str(m, "Key", Some(key))
  let body = @utf8.encode(@moonjson.dumps(@json.to_json(m)))
  let (_, meta) = self.client.do_put("/v1/operator/keyring", body, options, [])
  meta
}

///|
/// Remove an inactive Gossip encryption `key`.
pub async fn Operator::keyring_remove(
  self : Operator,
  key : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let m = jobj()
  put_str(m, "Key", Some(key))
  let body = @utf8.encode(@moonjson.dumps(@json.to_json(m)))
  let (resp, json) = self.client.do_request(
    "DELETE",
    "/v1/operator/keyring",
    self.client.write_query(options, []),
    body,
    self.client.resolve_token(options.token),
  )
  let _ = unwrap_response(resp, json)
  { request_time: 0L, }
}
