// The sorted-set commands, named as in redis-py. A sorted set maps members to scores and
// keeps members ordered by score; these expose rank, range and aggregation operations.

///|
/// `ZADD key [NX] [XX] [CH] score member...`: add or update members with their scores,
/// returning how many members changed (or, with `ch`, were added or updated).
pub async fn Client::zadd(
  self : Client,
  key : String,
  members : Array[(String, Double)],
  nx? : Bool,
  xx? : Bool,
  ch? : Bool,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"ZADD", arg_string(key)]
  if nx.unwrap_or(false) {
    args.push(b"NX")
  }
  if xx.unwrap_or(false) {
    args.push(b"XX")
  }
  if ch.unwrap_or(false) {
    args.push(b"CH")
  }
  for (m, s) in members {
    args.push(arg_double(s))
    args.push(arg_string(m))
  }
  expect_int64(self.command(args))
}

///|
/// `ZREM key member...`: remove the members, returning how many existed.
pub async fn Client::zrem(
  self : Client,
  key : String,
  members : Array[String],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"ZREM", arg_string(key)]
  for m in members {
    args.push(arg_string(m))
  }
  expect_int64(self.command(args))
}

///|
/// `ZSCORE key member`: the score of `member`, or `None` if absent.
pub async fn Client::zscore(
  self : Client,
  key : String,
  m : String,
) -> Double? raise RedisError {
  expect_score(self.command([b"ZSCORE", arg_string(key), arg_string(m)]))
}

///|
/// `ZMSCORE key member...`: the score of each member, `None` where absent, in order.
pub async fn Client::zmscore(
  self : Client,
  key : String,
  members : Array[String],
) -> Array[Double?] raise RedisError {
  let args : Array[Bytes] = [b"ZMSCORE", arg_string(key)]
  for m in members {
    args.push(arg_string(m))
  }
  let items = expect_array(self.command(args))
  items.map(expect_score)
}

///|
/// `ZINCRBY key increment member`: add `increment` to `member`'s score, returning the new
/// score.
pub async fn Client::zincrby(
  self : Client,
  key : String,
  increment : Double,
  m : String,
) -> Double raise RedisError {
  expect_double(
    self.command([
      b"ZINCRBY",
      arg_string(key),
      arg_double(increment),
      arg_string(m),
    ]),
  )
}

///|
/// `ZCARD key`: the number of members in the sorted set.
pub async fn Client::zcard(
  self : Client,
  key : String,
) -> Int64 raise RedisError {
  expect_int64(self.command([b"ZCARD", arg_string(key)]))
}

///|
/// `ZRANK key member`: the rank (0-based, lowest score first) of `member`, or `None` if
/// absent.
pub async fn Client::zrank(
  self : Client,
  key : String,
  m : String,
) -> Int64? raise RedisError {
  expect_index(self.command([b"ZRANK", arg_string(key), arg_string(m)]))
}

///|
/// `ZREVRANK key member`: the rank (0-based, highest score first) of `member`.
pub async fn Client::zrevrank(
  self : Client,
  key : String,
  m : String,
) -> Int64? raise RedisError {
  expect_index(self.command([b"ZREVRANK", arg_string(key), arg_string(m)]))
}

///|
/// `ZRANGE key start stop`: the members from `start` to `stop` (inclusive, negative from
/// the tail), lowest score first.
pub async fn Client::zrange(
  self : Client,
  key : String,
  start : Int32,
  stop : Int32,
) -> Array[String] raise RedisError {
  let items = expect_array(
    self.command([b"ZRANGE", arg_string(key), arg_int(start), arg_int(stop)]),
  )
  items.map(x => @utf8.decode_lossy(expect_bytes(x).unwrap()))
}

///|
/// `ZRANGE key start stop WITHSCORES`: the members and scores in rank order.
pub async fn Client::zrange_scores(
  self : Client,
  key : String,
  start : Int32,
  stop : Int32,
) -> Array[(String, Double)] raise RedisError {
  let items = expect_array(
    self.command([
      b"ZRANGE",
      arg_string(key),
      arg_int(start),
      arg_int(stop),
      b"WITHSCORES",
    ]),
  )
  decode_member_scores(items)
}

///|
/// `ZREVRANGE key start stop`: the members in rank order, highest score first.
pub async fn Client::zrevrange(
  self : Client,
  key : String,
  start : Int32,
  stop : Int32,
) -> Array[String] raise RedisError {
  let items = expect_array(
    self.command([b"ZREVRANGE", arg_string(key), arg_int(start), arg_int(stop)]),
  )
  items.map(x => @utf8.decode_lossy(expect_bytes(x).unwrap()))
}

///|
/// `ZREVRANGE key start stop WITHSCORES`: the members and scores, highest score first.
pub async fn Client::zrevrange_scores(
  self : Client,
  key : String,
  start : Int32,
  stop : Int32,
) -> Array[(String, Double)] raise RedisError {
  let items = expect_array(
    self.command([
      b"ZREVRANGE",
      arg_string(key),
      arg_int(start),
      arg_int(stop),
      b"WITHSCORES",
    ]),
  )
  decode_member_scores(items)
}

///|
/// `ZRANGEBYSCORE key min max [LIMIT offset count]`: members with scores in `[min, max]`
/// (use `(score` to exclude a bound), lowest score first.
pub async fn Client::zrangebyscore(
  self : Client,
  key : String,
  min : String,
  max : String,
  offset? : Int32,
  count? : Int32,
) -> Array[String] raise RedisError {
  let items = expect_array(
    self.command(zrangebyscore_args(key, min, max, offset, count, false)),
  )
  items.map(x => @utf8.decode_lossy(expect_bytes(x).unwrap()))
}

///|
/// `ZRANGEBYSCORE ... WITHSCORES`: the members and scores in score order.
pub async fn Client::zrangebyscore_scores(
  self : Client,
  key : String,
  min : String,
  max : String,
  offset? : Int32,
  count? : Int32,
) -> Array[(String, Double)] raise RedisError {
  let items = expect_array(
    self.command(zrangebyscore_args(key, min, max, offset, count, true)),
  )
  decode_member_scores(items)
}

///|
/// Build the `ZRANGEBYSCORE` argument array with the optional `WITHSCORES` and `LIMIT`.
fn zrangebyscore_args(
  key : String,
  min : String,
  max : String,
  offset : Int32?,
  count : Int32?,
  withscores : Bool,
) -> Array[Bytes] {
  let args : Array[Bytes] = [
    b"ZRANGEBYSCORE",
    arg_string(key),
    arg_string(min),
    arg_string(max),
  ]
  if withscores {
    args.push(b"WITHSCORES")
  }
  match (offset, count) {
    (Some(o), Some(c)) => {
      args.push(b"LIMIT")
      args.push(arg_int(o))
      args.push(arg_int(c))
    }
    _ => ()
  }
  args
}

///|
/// `ZREVRANGEBYSCORE key max min [LIMIT offset count]`: members with scores in `[min, max]`,
/// highest score first.
pub async fn Client::zrevrangebyscore(
  self : Client,
  key : String,
  max : String,
  min : String,
  offset? : Int32,
  count? : Int32,
) -> Array[String] raise RedisError {
  let items = expect_array(
    self.command(zrevrangebyscore_args(key, max, min, offset, count, false)),
  )
  items.map(x => @utf8.decode_lossy(expect_bytes(x).unwrap()))
}

///|
/// `ZREVRANGEBYSCORE ... WITHSCORES`: the members and scores, highest score first.
pub async fn Client::zrevrangebyscore_scores(
  self : Client,
  key : String,
  max : String,
  min : String,
  offset? : Int32,
  count? : Int32,
) -> Array[(String, Double)] raise RedisError {
  let items = expect_array(
    self.command(zrevrangebyscore_args(key, max, min, offset, count, true)),
  )
  decode_member_scores(items)
}

///|
/// Build the `ZREVRANGEBYSCORE` argument array (note redis takes `max` before `min`).
fn zrevrangebyscore_args(
  key : String,
  max : String,
  min : String,
  offset : Int32?,
  count : Int32?,
  withscores : Bool,
) -> Array[Bytes] {
  let args : Array[Bytes] = [
    b"ZREVRANGEBYSCORE",
    arg_string(key),
    arg_string(max),
    arg_string(min),
  ]
  if withscores {
    args.push(b"WITHSCORES")
  }
  match (offset, count) {
    (Some(o), Some(c)) => {
      args.push(b"LIMIT")
      args.push(arg_int(o))
      args.push(arg_int(c))
    }
    _ => ()
  }
  args
}
