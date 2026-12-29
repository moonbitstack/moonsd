// Redis Streams claim and introspection commands: XAUTOCLAIM, XCLAIM, and XINFO.

///|
/// The reply of `XAUTOCLAIM`: the next scan cursor, the claimed entries (empty fields
/// when `JUSTID` was requested), and any deleted entry IDs Redis pruned from the PEL.
pub(all) struct ClaimResult {
  next_id : String
  entries : Array[StreamEntry]
  deleted : Array[String]
}

///|
/// `XAUTOCLAIM key group consumer min-idle-time start [COUNT n] [JUSTID]`: automatically
/// take ownership of idle pending entries abandoned by crashed or slow consumers.
pub async fn Client::xautoclaim(
  self : Client,
  key : String,
  group : String,
  consumer : String,
  min_idle_time : Int64,
  start~ : String = "0-0",
  count? : Int32,
  justid? : Bool,
) -> ClaimResult raise RedisError {
  let args : Array[Bytes] = [
    b"XAUTOCLAIM",
    arg_string(key),
    arg_string(group),
    arg_string(consumer),
    arg_int64(min_idle_time),
    arg_string(start),
  ]
  push_some(args, b"COUNT", count.map(arg_int))
  let want_id = justid.unwrap_or(false)
  if want_id {
    args.push(b"JUSTID")
  }
  let items = expect_array(self.command(args))
  guard items.length() >= 2 else {
    raise Protocol("unexpected XAUTOCLAIM reply")
  }
  let next_id = expect_string_value(items[0])
  let entries : Array[StreamEntry] = if want_id {
    expect_array(items[1]).map(id => {
      id: expect_string_value(id),
      fields: [],
    })
  } else {
    decode_entries(items[1])
  }
  let deleted : Array[String] = if items.length() >= 3 {
    expect_array(items[2]).map(expect_string_value)
  } else {
    []
  }
  { next_id, entries, deleted, }
}

///|
/// `XCLAIM key group consumer min-idle-time id ... [IDLE ms] [TIME unix-ms]
/// [RETRYCOUNT count] [FORCE] [JUSTID]`: explicitly claim pending entries by ID.
pub async fn Client::xclaim(
  self : Client,
  key : String,
  group : String,
  consumer : String,
  min_idle_time : Int64,
  ids : Array[String],
  idle? : Int64,
  time? : Int64,
  retrycount? : Int64,
  force? : Bool,
  justid? : Bool,
) -> Array[StreamEntry] raise RedisError {
  let args : Array[Bytes] = [
    b"XCLAIM",
    arg_string(key),
    arg_string(group),
    arg_string(consumer),
    arg_int64(min_idle_time),
  ]
  for id in ids {
    args.push(arg_string(id))
  }
  push_some(args, b"IDLE", idle.map(arg_int64))
  push_some(args, b"TIME", time.map(arg_int64))
  push_some(args, b"RETRYCOUNT", retrycount.map(arg_int64))
  if force.unwrap_or(false) {
    args.push(b"FORCE")
  }
  let want_id = justid.unwrap_or(false)
  if want_id {
    args.push(b"JUSTID")
  }
  let reply = self.command(args)
  if want_id {
    expect_array(reply).map(id => { id: expect_string_value(id), fields: [], })
  } else {
    decode_entries(reply)
  }
}

///|
/// `XINFO STREAM key [FULL [COUNT n]]`: stream metadata as a protocol-neutral `Info`.
pub async fn Client::xinfo_stream(
  self : Client,
  key : String,
  full? : Bool,
  count? : Int32,
) -> Info raise RedisError {
  let args : Array[Bytes] = [b"XINFO", b"STREAM", arg_string(key)]
  if full.unwrap_or(false) {
    args.push(b"FULL")
    push_some(args, b"COUNT", count.map(arg_int))
  }
  decode_info(self.command(args))
}

///|
/// `XINFO GROUPS key`: consumer groups attached to `key`.
pub async fn Client::xinfo_groups(
  self : Client,
  key : String,
) -> Array[Info] raise RedisError {
  expect_array(self.command([b"XINFO", b"GROUPS", arg_string(key)])).map(
    decode_info,
  )
}

///|
/// `XINFO CONSUMERS key group`: consumers registered inside `group` on `key`.
pub async fn Client::xinfo_consumers(
  self : Client,
  key : String,
  group : String,
) -> Array[Info] raise RedisError {
  expect_array(
    self.command([b"XINFO", b"CONSUMERS", arg_string(key), arg_string(group)]),
  ).map(decode_info)
}
