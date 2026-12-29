///|
test "parse_invalidation handles key list, flush all, and non-invalidate pushes" {
  let keys_frame = @resp.Push([
    @resp.BulkString(b"invalidate"),
    @resp.Array([@resp.BulkString(b"user:1"), @resp.BulkString(b"user:2")]),
  ])
  assert_eq(
    @kart.parse_invalidation(keys_frame),
    Some(Keys(["user:1", "user:2"])),
  )

  let flush_frame = @resp.Push([@resp.BulkString(b"invalidate"), @resp.Null])
  assert_eq(@kart.parse_invalidation(flush_frame), Some(FlushAll))

  let pubsub_frame = @resp.Push([
    @resp.BulkString(b"message"),
    @resp.BulkString(b"chan"),
    @resp.BulkString(b"hello"),
  ])
  assert_eq(@kart.parse_invalidation(pubsub_frame), None)
}

///|
async test "TrackingClient caches reads and evicts on RESP3 invalidate push" {
  let pushes : Array[@resp.RespValue] = []
  let fake = @moonredis.FakeConn::new([
    @resp.BulkString(b"v1"),
    @resp.BulkString(b"v2"),
  ])
  let cache : @moonkart.Cache[String, Bytes] = @moonkart.lru_cache(cap=16)
  let tc = @kart.TrackingClient::new(@moonredis.Client::new(fake), cache, take_pushes=() => {
    let out = pushes.copy()
    pushes.clear()
    out
  })

  // First read hits L2 and warms L1.
  assert_eq(tc.get("k1"), Some(b"v1"))
  assert_eq(fake.sent().length(), 1)

  // Second read serves straight from L1 without hitting Redis.
  assert_eq(tc.get("k1"), Some(b"v1"))
  assert_eq(fake.sent().length(), 1)

  // Server pushes invalidation for k1; next read fetches v2.
  pushes.push(
    @resp.Push([
      @resp.BulkString(b"invalidate"),
      @resp.Array([@resp.BulkString(b"k1")]),
    ]),
  )
  assert_eq(tc.get("k1"), Some(b"v2"))
  assert_eq(fake.sent().length(), 2)

  // FlushAll push clears the entire local cache.
  assert_eq(
    tc.apply_push(@resp.Push([@resp.BulkString(b"invalidate"), @resp.Null])),
    -1,
  )
  assert_eq(cache.get("k1"), None)
}

///|
test "tracking_args builds BCAST prefix and flags" {
  let args = @kart.tracking_args(
    {
      ..@moonredis.tracking_default,
      enabled: true,
      bcast: true,
      noloop: true,
      redirect: Some(42),
    },
    prefixes=["user:", "cfg:"],
  )
  assert_eq(args[0], b"CLIENT")
  assert_eq(args[1], b"TRACKING")
  assert_eq(args[2], b"ON")
  assert_true(args.contains(b"BCAST"))
  assert_true(args.contains(b"PREFIX"))
  assert_true(args.contains(b"user:"))
  assert_true(args.contains(b"NOLOOP"))
  assert_true(args.contains(b"REDIRECT"))
  assert_true(args.contains(b"42"))
}
