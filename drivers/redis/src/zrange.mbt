// Sorted set range counts, pop, store, scan, and decode helpers.

///|
/// `ZCOUNT key min max`: the number of members with scores in `[min, max]`.
pub async fn Client::zcount(
  self : Client,
  key : String,
  min : String,
  max : String,
) -> Int64 raise RedisError {
  expect_int64(
    self.command([b"ZCOUNT", arg_string(key), arg_string(min), arg_string(max)]),
  )
}

///|
/// `ZREMRANGEBYRANK key start stop`: remove members by rank range, returning the removed.
pub async fn Client::zremrangebyrank(
  self : Client,
  key : String,
  start : Int32,
  stop : Int32,
) -> Int64 raise RedisError {
  expect_int64(
    self.command([
      b"ZREMRANGEBYRANK",
      arg_string(key),
      arg_int(start),
      arg_int(stop),
    ]),
  )
}

///|
/// `ZREMRANGEBYSCORE key min max`: remove members by score range, returning the removed.
pub async fn Client::zremrangebyscore(
  self : Client,
  key : String,
  min : String,
  max : String,
) -> Int64 raise RedisError {
  expect_int64(
    self.command([
      b"ZREMRANGEBYSCORE",
      arg_string(key),
      arg_string(min),
      arg_string(max),
    ]),
  )
}

///|
/// `ZPOPMIN key [count]`: remove and return the lowest-scoring `count` members and their
/// scores.
pub async fn Client::zpopmin(
  self : Client,
  key : String,
  count? : Int32,
) -> Array[(String, Double)] raise RedisError {
  let args : Array[Bytes] = [b"ZPOPMIN", arg_string(key)]
  match count {
    Some(n) => args.push(arg_int(n))
    None => ()
  }
  let items = expect_array(self.command(args))
  decode_member_scores(items)
}

///|
/// `ZPOPMAX key [count]`: remove and return the highest-scoring `count` members.
pub async fn Client::zpopmax(
  self : Client,
  key : String,
  count? : Int32,
) -> Array[(String, Double)] raise RedisError {
  let args : Array[Bytes] = [b"ZPOPMAX", arg_string(key)]
  match count {
    Some(n) => args.push(arg_int(n))
    None => ()
  }
  let items = expect_array(self.command(args))
  decode_member_scores(items)
}

///|
/// `ZUNIONSTORE destination numkeys key... [WEIGHTS w...] [AGGREGATE SUM|MIN|MAX]`: store
/// the union of the sorted sets, returning how many members the result has.
pub async fn Client::zunionstore(
  self : Client,
  destination : String,
  keys : Array[String],
  weights? : Array[Double],
  aggregate? : String,
) -> Int64 raise RedisError {
  self.zstore(b"ZUNIONSTORE", destination, keys, weights, aggregate)
}

///|
/// `ZINTERSTORE destination numkeys key... [WEIGHTS w...] [AGGREGATE SUM|MIN|MAX]`: store
/// the intersection of the sorted sets, returning how many members the result has.
pub async fn Client::zinterstore(
  self : Client,
  destination : String,
  keys : Array[String],
  weights? : Array[Double],
  aggregate? : String,
) -> Int64 raise RedisError {
  self.zstore(b"ZINTERSTORE", destination, keys, weights, aggregate)
}

///|
/// Build and send a `ZUNIONSTORE`/`ZINTERSTORE` command.
async fn Client::zstore(
  self : Client,
  op : Bytes,
  destination : String,
  keys : Array[String],
  weights : Array[Double]?,
  aggregate : String?,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [
    op,
    arg_string(destination),
    arg_int(keys.length()),
  ]
  for k in keys {
    args.push(arg_string(k))
  }
  match weights {
    Some(ws) => {
      args.push(b"WEIGHTS")
      for w in ws {
        args.push(arg_double(w))
      }
    }
    None => ()
  }
  match aggregate {
    Some(a) => {
      args.push(b"AGGREGATE")
      args.push(arg_string(a))
    }
    None => ()
  }
  expect_int64(self.command(args))
}

///|
/// `ZSCAN key cursor [MATCH pattern] [COUNT n]`: an incremental sorted-set member scan.
/// Returns the next cursor and the members found this call.
pub async fn Client::zscan(
  self : Client,
  key : String,
  cursor : String,
  pattern? : String,
  count? : Int32,
) -> (String, Array[String]) raise RedisError {
  let args : Array[Bytes] = [b"ZSCAN", arg_string(key), arg_string(cursor)]
  push_some(args, b"MATCH", pattern.map(arg_string))
  push_some(args, b"COUNT", count.map(arg_int))
  let arr = expect_array(self.command(args))
  guard arr.length() >= 2 else { raise Protocol("unexpected ZSCAN reply") }
  let next = @utf8.decode_lossy(expect_bytes(arr[0]).unwrap())
  let members = expect_array(arr[1])
  (next, members.map(x => @utf8.decode_lossy(expect_bytes(x).unwrap())))
}

///|
/// `ZRANDMEMBER key [count] [WITHSCORES]`: one or more random members, optionally with
/// scores.
pub async fn Client::zrandmember(
  self : Client,
  key : String,
  count? : Int32,
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [b"ZRANDMEMBER", arg_string(key)]
  match count {
    Some(n) => args.push(arg_int(n))
    None => ()
  }
  let items = expect_some(self.command(args))
  items.map(expect_string_value)
}

///|
/// `ZRANDMEMBER key count WITHSCORES`: random members with their scores. A negative `count`
/// may repeat a member.
pub async fn Client::zrandmember_scores(
  self : Client,
  key : String,
  count : Int32,
) -> Array[(String, Double)] raise RedisError {
  let args : Array[Bytes] = [
    b"ZRANDMEMBER",
    arg_string(key),
    arg_int(count),
    b"WITHSCORES",
  ]
  decode_member_scores(expect_array(self.command(args)))
}

///|
/// `BZPOPMIN key... timeout`: blocking pop of the lowest-scoring member across keys.
/// Returns `(key, member, score)`, or `None` on timeout.
pub async fn Client::bzpopmin(
  self : Client,
  keys : Array[String],
  timeout : Int32,
) -> (String, String, Double)? raise RedisError {
  let args : Array[Bytes] = [b"BZPOPMIN"]
  for k in keys {
    args.push(arg_string(k))
  }
  args.push(arg_int(timeout))
  decode_key_member_score(self.command(args))
}

///|
/// `BZPOPMAX key... timeout`: blocking pop of the highest-scoring member across keys.
pub async fn Client::bzpopmax(
  self : Client,
  keys : Array[String],
  timeout : Int32,
) -> (String, String, Double)? raise RedisError {
  let args : Array[Bytes] = [b"BZPOPMAX"]
  for k in keys {
    args.push(arg_string(k))
  }
  args.push(arg_int(timeout))
  decode_key_member_score(self.command(args))
}

///|
/// Decode an integer reply into an optional rank (`None` for a null reply).
fn expect_index(reply : @resp.RespValue) -> Int64? raise RedisError {
  match reply {
    @resp.Null => None
    other => Some(expect_int64(other))
  }
}

///|
/// Decode member/score pairs. RESP3 nests a pair for each member; RESP2, and `ZPOPMIN` with no
/// count under either, alternate them in one flat array.
fn decode_member_scores(
  items : Array[@resp.RespValue],
) -> Array[(String, Double)] raise RedisError {
  let out : Array[(String, Double)] = []
  if items is [@resp.Array(_), ..] {
    for item in items {
      guard item is @resp.Array([name, score]) else {
        raise Protocol("unexpected member/score pair")
      }
      out.push((expect_string_value(name), expect_double(score)))
    }
    return out
  }
  for i = 0; i < items.length(); i = i + 2 {
    let m = @utf8.decode_lossy(expect_bytes(items[i]).unwrap())
    let s = expect_double(items[i + 1])
    out.push((m, s))
  }
  out
}

///|
/// Decode a `[key, member, score]` reply into a tuple, `None` for a null reply.
fn decode_key_member_score(
  reply : @resp.RespValue,
) -> (String, String, Double)? raise RedisError {
  match reply {
    @resp.Null => None
    @resp.Array(items) => {
      guard items.length() == 3 else {
        raise Protocol("unexpected bzpop reply")
      }
      let key = @utf8.decode_lossy(expect_bytes(items[0]).unwrap())
      let m = @utf8.decode_lossy(expect_bytes(items[1]).unwrap())
      let score = expect_double(items[2])
      Some((key, m, score))
    }
    other =>
      raise Protocol("expected key/member/score, got " + @resp.resp_kind(other))
  }
}

///|
/// `ZMPOP numkeys key ... MIN|MAX [COUNT n]`: pop members with lowest or highest scores
/// from the first non-empty sorted set key.
pub async fn Client::zmpop(
  self : Client,
  keys : Array[String],
  max? : Bool,
  count? : Int32,
) -> (String, Array[(String, Double)])? raise RedisError {
  let args : Array[Bytes] = [b"ZMPOP", arg_int(keys.length())]
  for k in keys {
    args.push(arg_string(k))
  }
  args.push(if max.unwrap_or(false) { b"MAX" } else { b"MIN" })
  push_some(args, b"COUNT", count.map(arg_int))
  decode_zmpop_reply(self.command(args))
}

///|
/// `BZMPOP timeout numkeys key ... MIN|MAX [COUNT n]`: blocking `ZMPOP`.
pub async fn Client::bzmpop(
  self : Client,
  timeout : Double,
  keys : Array[String],
  max? : Bool,
  count? : Int32,
) -> (String, Array[(String, Double)])? raise RedisError {
  let args : Array[Bytes] = [
    b"BZMPOP",
    arg_double(timeout),
    arg_int(keys.length()),
  ]
  for k in keys {
    args.push(arg_string(k))
  }
  args.push(if max.unwrap_or(false) { b"MAX" } else { b"MIN" })
  push_some(args, b"COUNT", count.map(arg_int))
  decode_zmpop_reply(self.command(args))
}

///|
/// `ZRANGESTORE dst src min max [BYSCORE|BYLEX] [REV] [LIMIT offset count]`: store the
/// selected range in `dst`, returning its cardinality.
pub async fn Client::zrangestore(
  self : Client,
  destination : String,
  source : String,
  min : String,
  max : String,
  byscore? : Bool,
  bylex? : Bool,
  rev? : Bool,
  offset? : Int32,
  count? : Int32,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [
    b"ZRANGESTORE",
    arg_string(destination),
    arg_string(source),
    arg_string(min),
    arg_string(max),
  ]
  if byscore.unwrap_or(false) {
    args.push(b"BYSCORE")
  } else if bylex.unwrap_or(false) {
    args.push(b"BYLEX")
  }
  if rev.unwrap_or(false) {
    args.push(b"REV")
  }
  match (offset, count) {
    (Some(o), Some(c)) => {
      args.push(b"LIMIT")
      args.push(arg_int(o))
      args.push(arg_int(c))
    }
    _ => ()
  }
  expect_int64(self.command(args))
}

///|
fn decode_zmpop_reply(
  reply : @resp.RespValue,
) -> (String, Array[(String, Double)])? raise RedisError {
  match reply {
    @resp.Null => None
    @resp.Array(items) => {
      guard items.length() == 2 else {
        raise Protocol("unexpected ZMPOP reply")
      }
      let key = @utf8.decode_lossy(expect_bytes(items[0]).unwrap())
      let pairs = decode_member_scores(expect_array(items[1]))
      Some((key, pairs))
    }
    other =>
      raise Protocol("expected ZMPOP reply, got " + @resp.resp_kind(other))
  }
}
