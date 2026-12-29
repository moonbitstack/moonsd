// The bitmap commands, named as in redis-py. A bitmap is a sparse array of bits addressed
// by offset; these expose single-bit and range operations over them.

///|
/// `SETBIT key offset value`: set the bit at `offset` (0 or 1), returning its previous
/// value (0 or 1).
pub async fn Client::setbit(
  self : Client,
  key : String,
  offset : Int64,
  value : Int32,
) -> Int64 raise RedisError {
  expect_int64(
    self.command([b"SETBIT", arg_string(key), arg_int64(offset), arg_int(value)]),
  )
}

///|
/// `GETBIT key offset`: the bit at `offset` (0 or 1).
pub async fn Client::getbit(
  self : Client,
  key : String,
  offset : Int64,
) -> Int64 raise RedisError {
  expect_int64(self.command([b"GETBIT", arg_string(key), arg_int64(offset)]))
}

///|
/// `BITCOUNT key [start end]`: the number of set bits, optionally within a byte range.
pub async fn Client::bitcount(
  self : Client,
  key : String,
  start? : Int32,
  end? : Int32,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"BITCOUNT", arg_string(key)]
  match (start, end) {
    (Some(s), Some(e)) => {
      args.push(arg_int(s))
      args.push(arg_int(e))
    }
    _ => ()
  }
  expect_int64(self.command(args))
}

///|
/// `BITPOS key bit [start end]`: the first bit equal to `bit` (0 or 1), optionally within
/// a byte range. `-1` if none is found.
pub async fn Client::bitpos(
  self : Client,
  key : String,
  bit : Int32,
  start? : Int32,
  end? : Int32,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"BITPOS", arg_string(key), arg_int(bit)]
  match (start, end) {
    (Some(s), Some(e)) => {
      args.push(arg_int(s))
      args.push(arg_int(e))
    }
    _ => ()
  }
  expect_int64(self.command(args))
}

///|
/// `BITOP op dest key...`: store the bitwise `AND`/`OR`/`XOR` of the keys, or the `NOT`
/// of a single key, in `dest`, returning the result length in bytes.
pub async fn Client::bitop(
  self : Client,
  op : String,
  destination : String,
  keys : Array[String],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"BITOP", arg_string(op), arg_string(destination)]
  for k in keys {
    args.push(arg_string(k))
  }
  expect_int64(self.command(args))
}

///|
/// A subcommand for `BITFIELD` / `BITFIELD_RO`.
#derive(Eq, Debug)
pub(all) enum BitfieldOp {
  Get(encoding~ : String, offset~ : String)
  Set(encoding~ : String, offset~ : String, value~ : Int64)
  Incrby(encoding~ : String, offset~ : String, increment~ : Int64)
  Overflow(mode~ : String)
}

///|
fn push_bitfield_ops(args : Array[Bytes], ops : Array[BitfieldOp]) -> Unit {
  for op in ops {
    match op {
      Get(encoding~, offset~) => {
        args.push(b"GET")
        args.push(arg_string(encoding))
        args.push(arg_string(offset))
      }
      Set(encoding~, offset~, value~) => {
        args.push(b"SET")
        args.push(arg_string(encoding))
        args.push(arg_string(offset))
        args.push(arg_int64(value))
      }
      Incrby(encoding~, offset~, increment~) => {
        args.push(b"INCRBY")
        args.push(arg_string(encoding))
        args.push(arg_string(offset))
        args.push(arg_int64(increment))
      }
      Overflow(mode~) => {
        args.push(b"OVERFLOW")
        args.push(arg_string(mode))
      }
    }
  }
}

///|
fn decode_bitfield_reply(
  reply : @resp.RespValue,
) -> Array[Int64?] raise RedisError {
  let items = expect_array(reply)
  items.map(item => {
    match item {
      @resp.Null => None
      @resp.Integer(n) => Some(n)
      other =>
        raise Protocol(
          "expected bitfield integer, got " + @resp.resp_kind(other),
        )
    }
  })
}

///|
/// `BITFIELD key [GET|SET|INCRBY|OVERFLOW ...]`: read/modify arbitrary-width integer bit
/// fields stored inside a string key. `OVERFLOW` produces no slot in the reply array.
pub async fn Client::bitfield(
  self : Client,
  key : String,
  ops : Array[BitfieldOp],
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"BITFIELD", arg_string(key)]
  push_bitfield_ops(args, ops)
  decode_bitfield_reply(self.command(args))
}

///|
/// `BITFIELD_RO key GET encoding offset ...`: read-only variant safe for replicas.
pub async fn Client::bitfield_ro(
  self : Client,
  key : String,
  ops : Array[BitfieldOp],
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"BITFIELD_RO", arg_string(key)]
  push_bitfield_ops(args, ops)
  decode_bitfield_reply(self.command(args))
}
