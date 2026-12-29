// RESP3 client-side caching (`CLIENT TRACKING`) invalidation bridge for `@moonkart`.
// Parses out-of-band `Push(["invalidate", keys | null])` frames and dispatches them to
// an open `InvalidationSink`, with a built-in `KartSink` for `@moonkart.Cache`.

///|
/// Open contract receiving Redis `CLIENT TRACKING` invalidation notifications.
pub(open) trait InvalidationSink {
  /// Evict a single key from the local cache.
  fn invalidate(Self, String) -> Unit
  /// Evict all keys from the local cache (sent on `FLUSHDB` / `FLUSHALL` or null list).
  fn invalidate_all(Self) -> Unit
}

///|
/// A parsed RESP3 `invalidate` push message.
#derive(Eq, Debug)
pub(all) enum Invalidation {
  /// Specific keys that changed on the server.
  Keys(Array[String])
  /// Server requested flushing the entire local tracking cache (`null` key list).
  FlushAll
}

///|
/// `InvalidationSink` adapter over a `@moonkart.Cache[String, Bytes]`.
pub struct KartSink {
  cache : @moonkart.Cache[String, Bytes]
}

///|
/// Wrap a `@moonkart.Cache` as an `InvalidationSink`.
pub fn KartSink::new(cache : @moonkart.Cache[String, Bytes]) -> KartSink {
  { cache, }
}

///|
pub extend KartSink with InvalidationSink::{invalidate, invalidate_all}

///|
pub impl InvalidationSink for KartSink with fn invalidate(self, key : String) -> Unit {
  ignore(self.cache.invalidate(key))
}

///|
pub impl InvalidationSink for KartSink with fn invalidate_all(self) -> Unit {
  self.cache.invalidate_all()
}

///|
/// Parse a RESP3 `Push` frame if it is a Redis `CLIENT TRACKING` invalidation message:
/// `>2\r\n$10\r\ninvalidate\r\n*N\r\n...` or `>2\r\n$10\r\ninvalidate\r\n_\r\n`.
pub fn parse_invalidation(frame : @resp.RespValue) -> Invalidation? {
  guard frame is @resp.Push(items) && items.length() >= 2 else { return None }
  let tag = match items[0] {
    @resp.BulkString(b) => @utf8.decode_lossy(b[:])
    @resp.SimpleString(s) => s
    _ => return None
  }
  if tag != "invalidate" {
    return None
  }
  match items[1] {
    @resp.Null => Some(FlushAll)
    @resp.Array(keys) => {
      let out : Array[String] = []
      for k in keys {
        match k {
          @resp.BulkString(b) => out.push(@utf8.decode_lossy(b[:]))
          @resp.SimpleString(s) => out.push(s)
          _ => ()
        }
      }
      Some(Keys(out))
    }
    _ => None
  }
}

///|
/// Apply all invalidation frames in `pushes` to `sink`, returning the count of keys
/// invalidated (or `-1` if a `FlushAll` occurred).
pub fn dispatch_pushes(
  pushes : Array[@resp.RespValue],
  sink : &InvalidationSink,
) -> Int32 {
  let mut evicted : Int32 = 0
  let mut flushed = false
  for frame in pushes {
    match parse_invalidation(frame) {
      Some(FlushAll) => {
        sink.invalidate_all()
        flushed = true
      }
      Some(Keys(keys)) =>
        for key in keys {
          sink.invalidate(key)
          evicted += 1
        }
      None => ()
    }
  }
  if flushed {
    -1
  } else {
    evicted
  }
}

///|
/// Build the `CLIENT TRACKING ON ...` command arguments for `options` and optional
/// `BCAST` key `prefixes`.
pub fn tracking_args(
  options : @moonredis.TrackingOptions,
  prefixes~ : Array[String] = [],
) -> Array[Bytes] {
  let args : Array[Bytes] = [b"CLIENT", b"TRACKING", b"ON"]
  if options.bcast {
    args.push(b"BCAST")
    for prefix in prefixes {
      args.push(b"PREFIX")
      args.push(@utf8.encode(prefix))
    }
  }
  if options.optin {
    args.push(b"OPTIN")
  }
  if options.optout {
    args.push(b"OPTOUT")
  }
  if options.noloop {
    args.push(b"NOLOOP")
  }
  match options.redirect {
    Some(id) => {
      args.push(b"REDIRECT")
      args.push(@utf8.encode(id.to_string()))
    }
    None => ()
  }
  args
}

///|
/// Two-tier L1 (`@moonkart.Cache`) + L2 (Redis) client that automatically drains RESP3
/// `invalidate` push frames before serving reads from L1.
pub struct TrackingClient {
  client : @moonredis.Client
  cache : @moonkart.Cache[String, Bytes]
  sink : KartSink
  take_pushes : () -> Array[@resp.RespValue]
}

///|
/// Construct a `TrackingClient` over `client`, local `cache`, and a `take_pushes`
/// callback draining out-of-band RESP3 push frames from the transport.
pub fn TrackingClient::new(
  client : @moonredis.Client,
  cache : @moonkart.Cache[String, Bytes],
  take_pushes~ : () -> Array[@resp.RespValue] = () => [],
) -> TrackingClient {
  { client, cache, sink: KartSink::new(cache), take_pushes, }
}

///|
/// Drain pending server invalidation pushes and evict affected entries from L1.
pub fn TrackingClient::sync(self : TrackingClient) -> Int32 {
  dispatch_pushes((self.take_pushes)(), self.sink)
}

///|
/// Directly apply a single RESP3 push frame to the local L1 cache.
pub fn TrackingClient::apply_push(
  self : TrackingClient,
  frame : @resp.RespValue,
) -> Int32 {
  dispatch_pushes([frame], self.sink)
}

///|
/// Enable `CLIENT TRACKING` on the underlying Redis connection.
pub async fn TrackingClient::enable(
  self : TrackingClient,
  options : @moonredis.TrackingOptions,
  prefixes~ : Array[String] = [],
) -> Unit raise @moonredis.RedisError {
  @moonredis.status_ok(self.client.command(tracking_args(options, prefixes~)))
}

///|
/// Read `key` through L1 cache after applying pending invalidations, falling back to
/// Redis L2 on miss and caching the result locally.
pub async fn TrackingClient::get(
  self : TrackingClient,
  key : String,
) -> Bytes? raise @moonredis.RedisError {
  ignore(self.sync())
  match self.cache.get(key) {
    Some(hit) => Some(hit)
    None =>
      match self.client.get(key) {
        Some(value) => {
          self.cache.set(key, value)
          Some(value)
        }
        None => None
      }
  }
}

///|
/// Write `key` to Redis L2 and invalidate the local L1 copy.
pub async fn TrackingClient::set(
  self : TrackingClient,
  key : String,
  value : String,
  ex? : Int64,
  px? : Int64,
) -> Unit raise @moonredis.RedisError {
  let _ = self.client.set(key, value, ex?, px?)
  ignore(self.cache.invalidate(key))
}

///|
/// Delete `keys` from Redis L2 and evict them from the local L1 cache.
pub async fn TrackingClient::del(
  self : TrackingClient,
  keys : Array[String],
) -> Int64 raise @moonredis.RedisError {
  let removed = self.client.del(keys)
  for key in keys {
    ignore(self.cache.invalidate(key))
  }
  removed
}
