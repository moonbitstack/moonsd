///|
#derive(Eq, @debug.Debug)
pub(all) enum PeriodResult {
  PeriodAllowed
  PeriodHitQuota
  PeriodOverQuota
}

///|
pub extend PeriodResult with Eq::{equal, not_equal}

///|
pub extend PeriodResult with Debug::{to_repr}

///|
pub let period_script : String =
  #|-- to be compatible with aliyun redis, we cannot use `local key = KEYS[1]` to reuse the key
  #|local limit = tonumber(ARGV[1])
  #|local window = tonumber(ARGV[2])
  #|local current = redis.call("INCRBY", KEYS[1], 1)
  #|if current == 1 then
  #|    redis.call("expire", KEYS[1], window)
  #|end
  #|if current < limit then
  #|    return 1
  #|elseif current == limit then
  #|    return 2
  #|else
  #|    return 0
  #|end

///|
pub struct PeriodLimit {
  client : @moonredis.Client
  script : @moonredis.Script
  period_secs : Int32
  quota : Int32
  prefix : String
}

///|
pub fn PeriodLimit::new(
  client : @moonredis.Client,
  period_secs~ : Int32,
  quota~ : Int32,
  prefix~ : String = "",
) -> PeriodLimit {
  {
    client,
    script: @moonredis.Script::new(period_script),
    period_secs,
    quota,
    prefix,
  }
}

///|
pub async fn PeriodLimit::take(
  self : PeriodLimit,
  key : String,
) -> PeriodResult raise @moonredis.RedisError {
  let reply = self.script.run(self.client, [self.prefix + key], [
    self.quota.to_string(),
    self.period_secs.to_string(),
  ])
  match reply {
    Integer(code) =>
      match code {
        0 => PeriodOverQuota
        1 => PeriodAllowed
        2 => PeriodHitQuota
        _ =>
          raise @moonredis.Protocol(
            "unknown period-limit code: " + code.to_string(),
          )
      }
    _ => raise @moonredis.Protocol("a period-limit reply that is not a number")
  }
}

///|
pub let token_script : String =
  #|-- to be compatible with aliyun redis, we cannot use `local key = KEYS[1]` to reuse the key
  #|-- KEYS[1] as tokens_key
  #|-- KEYS[2] as timestamp_key
  #|local rate = tonumber(ARGV[1])
  #|local capacity = tonumber(ARGV[2])
  #|local now = tonumber(ARGV[3])
  #|local requested = tonumber(ARGV[4])
  #|local fill_time = capacity/rate
  #|local ttl = math.floor(fill_time*2)
  #|local last_tokens = tonumber(redis.call("get", KEYS[1]))
  #|if last_tokens == nil then
  #|    last_tokens = capacity
  #|end
  #|
  #|local last_refreshed = tonumber(redis.call("get", KEYS[2]))
  #|if last_refreshed == nil then
  #|    last_refreshed = 0
  #|end
  #|
  #|local delta = math.max(0, now-last_refreshed)
  #|local filled_tokens = math.min(capacity, last_tokens+(delta*rate))
  #|local allowed = filled_tokens >= requested
  #|local new_tokens = filled_tokens
  #|if allowed then
  #|    new_tokens = filled_tokens - requested
  #|end
  #|
  #|redis.call("setex", KEYS[1], ttl, new_tokens)
  #|redis.call("setex", KEYS[2], ttl, now)
  #|
  #|return allowed

///|
pub struct TokenLimit {
  client : @moonredis.Client
  script : @moonredis.Script
  rate : Int32
  burst : Int32
  token_key : String
  ts_key : String
  rescue : @moonward.Bucket
  mut alive : Bool
  mut probing : Bool
}

///|
pub fn TokenLimit::new(
  client : @moonredis.Client,
  rate~ : Int32,
  burst~ : Int32,
  key~ : String,
) -> TokenLimit {
  {
    client,
    script: @moonredis.Script::new(token_script),
    rate,
    burst,
    token_key: "{" + key + "}.tokens",
    ts_key: "{" + key + "}.ts",
    rescue: @moonward.Bucket::new(
      rate.to_double(),
      burst=if burst <= 0 { 0.0 } else { burst.to_double() },
    ),
    alive: true,
    probing: false,
  }
}

///|
pub fn TokenLimit::rescue(self : TokenLimit) -> @moonward.Bucket {
  self.rescue
}

///|
pub async fn TokenLimit::allow(self : TokenLimit, now_ms : Int64) -> Bool {
  self.allow_n(1, now_ms)
}

///|
pub async fn TokenLimit::allow_n(
  self : TokenLimit,
  n : Int32,
  now_ms : Int64,
) -> Bool {
  if !self.alive {
    return self.rescue.take(now_ms * 1_000_000L, n=n.to_double())
  }
  let reply = self.script.run(self.client, [self.token_key, self.ts_key], [
    self.rate.to_string(),
    self.burst.to_string(),
    (now_ms / 1000L).to_string(),
    n.to_string(),
  ]) catch {
    _ => {
      self.alive = false
      return self.rescue.take(now_ms * 1_000_000L, n=n.to_double())
    }
  }
  match reply {
    Integer(code) => code == 1L
    Null => false
    _ => {
      self.alive = false
      self.rescue.take(now_ms * 1_000_000L, n=n.to_double())
    }
  }
}

///|
pub fn TokenLimit::is_alive(self : TokenLimit) -> Bool {
  self.alive
}

///|
pub fn TokenLimit::mark_down(self : TokenLimit) -> Unit {
  self.alive = false
}

///|
pub fn TokenLimit::mark_alive(self : TokenLimit) -> Unit {
  self.alive = true
}

///|
pub fn TokenLimit::probing(self : TokenLimit) -> Bool {
  self.probing
}

///|
pub async fn TokenLimit::probe(self : TokenLimit) -> Bool {
  let answered = try {
    let _ = self.client.ping()
    true
  } catch {
    _ => false
  }
  self.alive = answered
  answered
}

///|
pub async fn TokenLimit::probe_forever(
  self : TokenLimit,
  interval_ms~ : Int32 = 100,
  report~ : (Bool) -> Unit = _alive => (),
) -> Unit {
  self.probing = true
  while true {
    let alive = self.probe()
    report(alive)
    @async.sleep(interval_ms)
  }
}
