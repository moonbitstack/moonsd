// Unit tests for configuration layering (`@moonknob`) and error classification (`@moonward`).

///|
test "config: TlsConfig::resolve layers preset, record, and flat args" {
  let preset = TlsConfig::resolve()
  assert_true(preset == default_tls)
  let base = TlsConfig::resolve(enabled=true, server_name="etcd.local")
  assert_true(base.enabled)
  assert_eq(base.server_name, "etcd.local")
  let overridden = TlsConfig::resolve(config=base, server_name="node1.local")
  assert_true(overridden.enabled)
  assert_eq(overridden.server_name, "node1.local")
}

///|
test "config: ClientConfig::resolve layers preset, record, and flat args" {
  let base = ClientConfig::resolve(
    endpoints=["127.0.0.1:2379"],
    username="root",
    dial_timeout_millis=3000,
  )
  assert_eq(base.endpoints, ["127.0.0.1:2379"])
  assert_eq(base.username, "root")
  assert_eq(base.dial_timeout_millis, 3000)
  let next = ClientConfig::resolve(config=base, token="tok-123")
  assert_eq(next.username, "root")
  assert_eq(next.token, "tok-123")
}

///|
test "errors: EtcdError classifies into moonward ErrorClass" {
  assert_eq(EtcdError::Compacted(42L).error_class(), @moonward.Refused)
  assert_eq(EtcdError::FutureRev(99L).error_class(), @moonward.Refused)
  assert_eq(
    EtcdError::Refused({ code: 14, message: "down", }).error_class(),
    @moonward.Broken,
  )
  assert_eq(
    EtcdError::Refused({ code: 4, message: "deadline", }).error_class(),
    @moonward.Broken,
  )
  assert_eq(
    EtcdError::Refused({ code: 8, message: "quota", }).error_class(),
    @moonward.Exceeded,
  )
  assert_eq(
    EtcdError::Refused({ code: 3, message: "bad arg", }).error_class(),
    @moonward.Refused,
  )
}

///|
test "error: Status and EtcdError messages render" {
  let s : Status = { code: 14, message: "unavailable", }
  assert_eq(s.to_string(), "rpc error: code = 14 desc = unavailable")
  let compacted = Compacted(7L)
  assert_eq(
    compacted.message(),
    "etcdserver: mvcc: required revision has been compacted: 7",
  )
  let future = FutureRev(9L)
  assert_eq(
    future.message(),
    "etcdserver: mvcc: required revision is a future revision: 9",
  )
}
