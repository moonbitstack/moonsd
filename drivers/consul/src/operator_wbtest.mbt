///|
test "Refused implements ErrorClassified" {
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::Status(429, "slow down")),
    @moonward.ErrorClass::Exceeded,
  )
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::Status(503, "unavailable")),
    @moonward.ErrorClass::Broken,
  )
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::Transport("reset")),
    @moonward.ErrorClass::Broken,
  )
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::Status(403, "denied")),
    @moonward.ErrorClass::Refused,
  )
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::NotFound),
    @moonward.ErrorClass::Refused,
  )
  assert_eq(
    @moonward.ErrorClassified::error_class(Refused::Param("bad")),
    @moonward.ErrorClass::Refused,
  )
}

///|
test "moonknob resolve layers Config, QueryOptions, WriteOptions" {
  let cfg = Config::resolve(
    config=config_with_address("10.0.0.1:8500"),
    partition=Some("edge"),
    consistency=Consistent,
  )
  assert_eq(cfg.address, "10.0.0.1:8500")
  assert_eq(cfg.partition, Some("edge"))
  assert_eq(cfg.consistency, Consistent)

  let q = QueryOptions::resolve(
    options={ ..default_query_options, partition: Some("p1"), },
    datacenter=Some("dc2"),
  )
  assert_eq(q.partition, Some("p1"))
  assert_eq(q.datacenter, Some("dc2"))

  let q_base = QueryOptions::resolve(
    options={ ..default_query_options, partition: Some("p1"), },
    partition=Some("p2"),
    wins=@moonknob.Wins::Base,
  )
  assert_eq(q_base.partition, Some("p1"))

  let w = WriteOptions::resolve(partition=Some("edge"), token=Some("tok"))
  assert_eq(w.partition, Some("edge"))
  assert_eq(w.token, Some("tok"))
}

///|
test "next_wait_index and monotonic_revision handle zero and rollback" {
  assert_eq(next_wait_index(0UL, 0UL), 1UL)
  assert_eq(next_wait_index(0UL, 42UL), 42UL)
  assert_eq(next_wait_index(500UL, 12UL), 0UL)
  assert_eq(next_wait_index(10UL, 15UL), 15UL)
  assert_eq(monotonic_revision(10UL, 15UL), 15UL)
  assert_eq(monotonic_revision(500UL, 12UL), 501UL)
  assert_eq(monotonic_revision(10UL, 10UL), 11UL)
}

///|
test "Vivaldi estimate_rtt_ms and sort_by_rtt" {
  let a : CoordinateValue = {
    vec: [0.0, 0.0, 0.0],
    error: 0.1,
    adjustment: 0.0,
    height: 0.001,
  }
  let b : CoordinateValue = {
    vec: [0.003, 0.004, 0.0],
    error: 0.1,
    adjustment: 0.002,
    height: 0.001,
  }
  // sqrt(0.003^2 + 0.004^2) = 0.005; + 0.001 + 0.001 + 0.002 = 0.009s = 9.0ms
  let rtt = estimate_rtt_ms(a, b)
  assert_true((rtt - 9.0).abs() < 1.0e-9)
  assert_eq(rtt, estimate_rtt_ms(b, a))

  // Negative adjustment that would push RTT negative falls back to dist >= 0
  let c : CoordinateValue = {
    vec: [0.0, 0.0, 0.0],
    error: 0.1,
    adjustment: -10.0,
    height: 0.001,
  }
  let clamped = estimate_rtt_ms(a, c)
  assert_true((clamped - 2.0).abs() < 1.0e-9)

  let entries : Array[CoordinateEntry] = [
    { node: "missing", segment: None, coord: None, },
    { node: "far", segment: None, coord: Some(b), },
    { node: "near", segment: None, coord: Some(a), },
  ]
  let sorted = sort_by_rtt(a, entries)
  assert_eq(sorted[0].node, "near")
  assert_eq(sorted[1].node, "far")
  assert_eq(sorted[2].node, "missing")
}

///|
async test "Operator Raft, Autopilot and Keyring endpoints" {
  let fake = FakeTransport::new([
    json_response(
      "{\"Servers\":[{\"ID\":\"n1\",\"Node\":\"agent-1\",\"Address\":\"127.0.0.1:8300\",\"Leader\":true,\"ProtocolVersion\":\"3\",\"Voter\":true}],\"Index\":9}",
    ),
    json_response("{}"),
    json_response(
      "{\"Healthy\":true,\"FailureTolerance\":1,\"Servers\":[{\"ID\":\"n1\",\"Name\":\"agent-1\",\"Address\":\"127.0.0.1:8300\",\"SerfStatus\":\"alive\",\"Version\":\"1.20.0\",\"Leader\":true,\"LastContact\":\"0s\",\"LastTerm\":1,\"LastIndex\":9,\"Healthy\":true,\"Voter\":true,\"StableSince\":\"2026-01-01T00:00:00Z\"}]}",
    ),
    json_response(
      "[{\"WAN\":false,\"Datacenter\":\"dc1\",\"Segment\":\"\",\"Keys\":{\"abc\":1},\"NumNodes\":1}]",
    ),
    json_response("{}"),
  ])
  let client = Client::with_address("127.0.0.1:8500", fake)
  let op = client.operator()
  let (raft, _) = op.raft_get_configuration()
  assert_eq(raft.servers.length(), 1)
  assert_eq(raft.servers[0].id, "n1")
  assert_true(raft.servers[0].leader)
  assert_eq(raft.index, 9UL)

  let _ = op.raft_remove_peer_by_id("dead-1")
  let (health, _) = op.autopilot_server_health()
  assert_true(health.healthy)
  assert_eq(health.failure_tolerance, 1)

  let (rings, _) = op.keyring_list()
  assert_eq(rings.length(), 1)
  assert_eq(rings[0].num_nodes, 1)

  let _ = op.keyring_remove("old-key")
  let seen = fake.seen()
  assert_true(seen[0].url.contains("/v1/operator/raft/configuration"))
  assert_eq(seen[1].verb, "DELETE")
  assert_true(seen[1].url.contains("id=dead-1"))
  assert_true(seen[2].url.contains("/v1/operator/autopilot/health"))
  assert_true(seen[3].url.contains("/v1/operator/keyring"))
  assert_eq(seen[4].verb, "DELETE")
}

///|
async test "ConfigEntries round-trips IngressGateway, TerminatingGateway and RawEntry" {
  let fake = FakeTransport::new([
    json_response(
      "{\"Kind\":\"ingress-gateway\",\"Name\":\"igw\",\"Listeners\":[{\"Port\":8080,\"Protocol\":\"http\",\"Services\":[{\"Name\":\"web\",\"Hosts\":[\"a.example\"]}]}]}",
    ),
    json_response(
      "{\"Kind\":\"terminating-gateway\",\"Name\":\"tgw\",\"Services\":[{\"Name\":\"db\",\"SNI\":\"db.internal\"}]}",
    ),
    json_response(
      "{\"Kind\":\"future-kind\",\"Name\":\"custom-1\",\"ExtraField\":42}",
    ),
  ])
  let client = Client::with_address("127.0.0.1:8500", fake)
  let ce = client.config_entries()
  let (e1, _) = ce.get("ingress-gateway", "igw")
  guard e1 is IngressGateway(igw) else { fail("expected IngressGateway") }
  assert_eq(igw.name, "igw")
  let (e2, _) = ce.get("terminating-gateway", "tgw")
  guard e2 is TerminatingGateway(tgw) else {
    fail("expected TerminatingGateway")
  }
  assert_eq(tgw.name, "tgw")
  let (e3, _) = ce.get("future-kind", "custom-1")
  guard e3 is RawEntry(kind="future-kind", name="custom-1", body~) else {
    fail("expected RawEntry")
  }
  assert_true(@moonjson.get_int(body, "ExtraField") == Some(42))
}

///|
async test "Catalog and Health support multi-tag, service-meta and merge_central_config" {
  let fake = FakeTransport::new([
    json_response("[]"),
    json_response("[]"),
    json_response("[]"),
  ])
  let client = Client::with_address("127.0.0.1:8500", fake)
  let _ = client
    .catalog()
    .service(
      "api/v1",
      tags=["primary", "v2"],
      service_meta=Map([("tier", "gold")]),
      merge_central_config=true,
    )
  let _ = client
    .health()
    .service(
      "api/v1",
      passing=true,
      tags=["primary", "v2"],
      service_meta=Map([("tier", "gold")]),
      merge_central_config=true,
    )
  let _ = client.health().connect_service("api/v1", passing=true, tags=["mesh"])
  let seen = fake.seen()
  assert_true(seen[0].url.contains("/v1/catalog/service/api%2Fv1"))
  assert_true(seen[0].url.contains("tag=primary"))
  assert_true(seen[0].url.contains("tag=v2"))
  assert_true(seen[0].url.contains("merge-central-config=true"))
  assert_true(seen[1].url.contains("/v1/health/service/api%2Fv1"))
  assert_true(seen[1].url.contains("passing=true"))
  assert_true(seen[2].url.contains("/v1/health/connect/api%2Fv1"))
  assert_true(seen[2].url.contains("tag=mesh"))
}

///|
test "WatchKind escapes dynamic path segments" {
  let (svc_path, _) = watch_request(Service("api/v1?x=1", passing=true))
  assert_eq(svc_path, "/v1/health/service/api%2Fv1%3Fx%3D1")
  let (chk_path, _) = watch_request(Checks("a/b"))
  assert_eq(chk_path, "/v1/health/checks/a%2Fb")
  let (st_path, _) = watch_request(State("passing/x"))
  assert_eq(st_path, "/v1/health/state/passing%2Fx")
  let (kv_path, _) = watch_request(Key("dir/my key"))
  assert_eq(kv_path, "/v1/kv/dir/my%20key")
}
