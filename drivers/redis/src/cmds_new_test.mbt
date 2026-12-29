///|
test "RedisError error_class maps Refused, Exceeded, and Broken" {
  assert_eq(
    @moonredis.Reply("WRONGTYPE Operation against wrong kind").error_class(),
    @moonward.Refused,
  )
  assert_eq(
    @moonredis.Reply("OOM command not allowed").error_class(),
    @moonward.Exceeded,
  )
  assert_eq(
    @moonredis.Reply("TRYAGAIN multiple keys").error_class(),
    @moonward.Exceeded,
  )
  assert_eq(@moonredis.Aborted.error_class(), @moonward.Exceeded)
  assert_eq(@moonredis.Closed.error_class(), @moonward.Broken)
  assert_eq(@moonredis.Connection("reset").error_class(), @moonward.Broken)
  assert_eq(@moonredis.Protocol("bad frame").error_class(), @moonward.Broken)
}

///|
test "moonknob resolve merges preset, config, and flat overrides" {
  let pool = @moonredis.PoolOptions::resolve(max_idle=24, max_active=64)
  assert_eq(pool.max_idle, 24)
  assert_eq(pool.max_active, 64)
  assert_eq(pool.min_idle, 1)

  let opts = @moonredis.ClientOptions::resolve(
    host="redis.local",
    port=6380,
    db=2,
    pool~,
  )
  assert_eq(opts.host, "redis.local")
  assert_eq(opts.port, 6380)
  assert_eq(opts.db, 2)
  assert_eq(opts.pool.max_active, 64)
}

///|
async test "RD04-RD07 commands encode wires and decode replies" {
  let fake = @moonredis.FakeConn::new([
    @resp.Integer(4L),
    @resp.Array([@resp.Integer(0L), @resp.Integer(5L), @resp.Null]),
    @resp.Array([
      @resp.BulkString(b"list1"),
      @resp.Array([@resp.BulkString(b"a"), @resp.BulkString(b"b")]),
    ]),
    @resp.Integer(2L),
    @resp.Array([@resp.Integer(1L), @resp.Integer(0L)]),
    @resp.Integer(3L),
    @resp.Array([@resp.Integer(1L), @resp.Integer(1L)]),
    @resp.Array([
      @resp.BulkString(b"z1"),
      @resp.Array([@resp.BulkString(b"m1"), @resp.BulkString(b"1.5")]),
    ]),
    @resp.Integer(2L),
    @resp.Integer(1L),
    @resp.Array([
      @resp.BulkString(b"100-0"),
      @resp.Array([
        @resp.Array([
          @resp.BulkString(b"10-0"),
          @resp.Array([@resp.BulkString(b"k"), @resp.BulkString(b"v")]),
        ]),
      ]),
      @resp.Array([@resp.BulkString(b"9-0")]),
    ]),
    @resp.Array([
      @resp.BulkString(b"name"),
      @resp.BulkString(b"g1"),
      @resp.BulkString(b"pending"),
      @resp.Integer(2L),
    ]),
  ])
  let c = @moonredis.Client::new(fake)

  assert_eq(c.lcs("a", "b", len_only=true), @resp.Integer(4L))
  assert_eq(
    c.bitfield("bf", [
      Set(encoding="u8", offset="0", value=5L),
      Overflow(mode="FAIL"),
      Incrby(encoding="u8", offset="0", increment=255L),
    ]),
    [Some(0L), Some(5L), None],
  )
  assert_eq(
    c.lmpop(["list1"], right=true, count=2),
    Some(("list1", [b"a", b"b"])),
  )
  assert_eq(c.lpos("list1", "a", rank=1), Some(2L))
  assert_eq(c.smismember("s1", ["x", "y"]), [true, false])
  assert_eq(c.sintercard(["s1", "s2"], limit=10), 3L)
  assert_eq(c.hpexpire("h1", 5000L, ["f1", "f2"], mode="NX"), [1L, 1L])
  assert_eq(c.zmpop(["z1"], count=1), Some(("z1", [("m1", 1.5)])))
  assert_eq(c.zrangestore("dst", "src", "0", "10", byscore=true), 2L)
  assert_eq(
    c.geosearchstore("gdst", "gsrc", longitude=1.0, latitude=2.0, radius=100.0),
    1L,
  )
  let claim = c.xautoclaim("mystream", "g1", "c2", 1000L)
  assert_eq(claim.next_id, "100-0")
  assert_eq(claim.entries.length(), 1)
  assert_eq(claim.entries[0].id, "10-0")
  assert_eq(claim.deleted, ["9-0"])
  let info = c.xinfo_stream("mystream")
  assert_eq(info.text("name"), Some("g1"))
}

///|
async test "CLUSTER SHARDS, ReadPolicy, and cross-slot mget_all" {
  let shards_reply = @resp.Array([
    @resp.RespMap([
      (
        @resp.BulkString(b"slots"),
        @resp.Array([@resp.Integer(0L), @resp.Integer(8191L)]),
      ),
      (
        @resp.BulkString(b"nodes"),
        @resp.Array([
          @resp.RespMap([
            (@resp.BulkString(b"ip"), @resp.BulkString(b"10.0.0.1")),
            (@resp.BulkString(b"port"), @resp.Integer(7000L)),
            (@resp.BulkString(b"role"), @resp.BulkString(b"master")),
            (@resp.BulkString(b"health"), @resp.BulkString(b"online")),
          ]),
          @resp.RespMap([
            (@resp.BulkString(b"ip"), @resp.BulkString(b"10.0.0.2")),
            (@resp.BulkString(b"port"), @resp.Integer(7001L)),
            (@resp.BulkString(b"role"), @resp.BulkString(b"replica")),
            (@resp.BulkString(b"health"), @resp.BulkString(b"online")),
          ]),
        ]),
      ),
    ]),
  ])
  let shards = @moonredis.decode_cluster_shards(shards_reply)
  assert_eq(shards.length(), 1)
  assert_eq(shards[0].primary, "10.0.0.1:7000")
  assert_eq(shards[0].replicas, ["10.0.0.2:7001"])
  assert_eq(
    @moonredis.pick_shard_node(shards, 100, @moonredis.Primary),
    Some("10.0.0.1:7000"),
  )
  assert_eq(
    @moonredis.pick_shard_node(shards, 100, @moonredis.PreferReplica),
    Some("10.0.0.2:7001"),
  )

  let fake_a = @moonredis.FakeConn::handler(args => {
    @resp.Array(args[1:].to_owned().map(k => @resp.BulkString(b"val:" + k)))
  })
  let fake_b = @moonredis.FakeConn::handler(args => {
    @resp.Array(args[1:].to_owned().map(k => @resp.BulkString(b"val:" + k)))
  })
  let topo = @moonredis.ClusterTopology::new([
    @moonredis.ClusterSlot::new(0, 8191, "a"),
    @moonredis.ClusterSlot::new(8192, 16383, "b"),
  ])
  let cc = @moonredis.ClusterClient::new([("a", fake_a), ("b", fake_b)], topo)
  let vals = cc.mget_all(["alpha", "beta", "gamma"])
  assert_eq(vals, [Some(b"val:alpha"), Some(b"val:beta"), Some(b"val:gamma")])
}

///|
async test "SentinelMaster applies +switch-master and verifies ROLE" {
  let ev = @moonredis.parse_switch_master(
    "mymaster 127.0.0.1 6379 127.0.0.1 6380",
  )
  assert_eq(
    ev,
    Some({
      name: "mymaster",
      old_addr: "127.0.0.1:6379",
      new_addr: "127.0.0.1:6380",
    }),
  )
  let sentinel_fake = @moonredis.FakeConn::new([
    @resp.Array([@resp.BulkString(b"127.0.0.1"), @resp.BulkString(b"6379")]),
  ])
  let master = @moonredis.SentinelMaster::new(
    "mymaster",
    @moonredis.SentinelClient::new([sentinel_fake]),
  )
  let replica_conn = @moonredis.FakeConn::new([
    @resp.Array([@resp.BulkString(b"slave")]),
  ])
  let mut rejected = false
  ignore(master.connect_master(_ => replica_conn)) catch {
    @moonredis.Connection(_) => rejected = true
    _ => ()
  }
  assert_true(rejected)
  assert_true(master.apply_switch("mymaster 127.0.0.1 6379 127.0.0.1 6380"))
  assert_eq(master.current_addr(), Some("127.0.0.1:6380"))
  assert_true(!master.apply_switch("other 127.0.0.1 6379 127.0.0.1 6381"))
}
