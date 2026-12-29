// A managed connection pool backed by `@moonpool/async.AsyncPool`.
// Enforces `max_active` backpressure, `max_idle` retention, `idle_timeout` eviction,
// optional `PING` health checks on borrow, and structured accounting via `books()`.

///|
/// A pool of connections to one Redis server managed by `@moonpool/async.AsyncPool`.
pub struct Pool {
  options : @moonredis.ClientOptions
  inner : @mpasync.AsyncPool[Connection]
}

///|
/// Build a `@moonpool.Limits` record from `PoolOptions`.
fn pool_limits(opts : @moonredis.PoolOptions) -> @moonpool.Limits {
  let size = if opts.max_active > 0 {
    opts.max_active
  } else if opts.max_idle > 0 {
    opts.max_idle
  } else {
    10
  }
  let idle = if opts.max_idle > 0 { opts.max_idle } else { size }
  let min_idle = if opts.min_idle < 0 {
    0
  } else if opts.min_idle > idle {
    idle
  } else {
    opts.min_idle
  }
  let keep = if opts.idle_timeout > 0 {
    @moondate.Span::new(millis=opts.idle_timeout)
  } else {
    @moonpool.forever
  }
  @moonpool.Limits::new(size~, idle~, min_idle~, keep~)
}

///|
/// Map a `PoolError` from `@moonpool/async` to a `RedisError`.
fn map_pool_error(err : Error) -> @moonredis.RedisError {
  match err {
    @moonredis.Reply(m) => @moonredis.Reply(m)
    @moonredis.Connection(m) => @moonredis.Connection(m)
    @moonredis.Protocol(m) => @moonredis.Protocol(m)
    @moonredis.Closed => @moonredis.Closed
    @moonredis.Aborted => @moonredis.Aborted
    @mpasync.PoolError::Closed => @moonredis.Closed
    @mpasync.PoolError::Shed => @moonredis.Reply("ERR pool shed")
    @mpasync.PoolError::Timeout => @moonredis.Reply("ERR pool acquire timeout")
    @mpasync.PoolError::Exhausted => @moonredis.Reply("ERR pool exhausted")
    _ => @moonredis.Connection(err.to_string())
  }
}

///|
/// Create a managed pool for `options`.
pub fn Pool::new(
  options : @moonredis.ClientOptions,
  now? : () -> Int64,
  wait_timeout? : @moondate.Span,
  max_waiters~ : Int32 = 1024,
) -> Pool {
  let lim = pool_limits(options.pool)
  let health : (async (Connection) -> Bool)? = if options.pool.health_check {
    Some(async fn(conn : Connection) -> Bool {
      let client = @moonredis.Client::new(conn)
      try {
        let _ = client.ping()
        true
      } catch {
        _ => false
      }
    })
  } else {
    None
  }
  let create : async () -> Connection = async fn() -> Connection {
    Connection::connect(options)
  }
  let destroy : async (Connection) -> Unit = conn => conn.conn.close()
  let inner : @mpasync.AsyncPool[Connection] = match
    (health, now, wait_timeout) {
    (Some(h), Some(clock), Some(wt)) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        health=h,
        limits=lim,
        now=clock,
        wait_timeout=wt,
        max_waiters~,
      )
    (Some(h), Some(clock), None) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        health=h,
        limits=lim,
        now=clock,
        max_waiters~,
      )
    (Some(h), None, Some(wt)) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        health=h,
        limits=lim,
        wait_timeout=wt,
        max_waiters~,
      )
    (Some(h), None, None) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        health=h,
        limits=lim,
        max_waiters~,
      )
    (None, Some(clock), Some(wt)) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        limits=lim,
        now=clock,
        wait_timeout=wt,
        max_waiters~,
      )
    (None, Some(clock), None) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        limits=lim,
        now=clock,
        max_waiters~,
      )
    (None, None, Some(wt)) =>
      @mpasync.AsyncPool::new(
        create,
        destroy~,
        limits=lim,
        wait_timeout=wt,
        max_waiters~,
      )
    (None, None, None) =>
      @mpasync.AsyncPool::new(create, destroy~, limits=lim, max_waiters~)
  }
  { options, inner, }
}

///|
/// Borrow a connection from the pool, waiting up to `wait_timeout` when at `max_active`.
pub async fn Pool::acquire(
  self : Pool,
) -> Connection raise @moonredis.RedisError {
  self.inner.acquire() catch {
    err => raise map_pool_error(err)
  }
}

///|
/// Backwards-compatible alias for `Pool::acquire`.
pub async fn Pool::get(self : Pool) -> Connection raise @moonredis.RedisError {
  self.acquire()
}

///|
/// Return a healthy connection to the pool.
pub async fn Pool::release(self : Pool, conn : Connection) -> Unit {
  self.inner.release(conn)
}

///|
/// Backwards-compatible alias for `Pool::release`.
pub async fn Pool::put(self : Pool, conn : Connection) -> Unit {
  self.release(conn)
}

///|
/// Discard a broken connection so the pool releases its active slot and closes it.
pub async fn Pool::discard(self : Pool, conn : Connection) -> Unit {
  self.inner.discard(conn)
}

///|
/// Borrow a connection for the duration of `f`, releasing it automatically when `f`
/// completes or discarding it when `f` raises a broken transport error.
pub async fn[R] Pool::with_conn(
  self : Pool,
  f : async (Connection) -> R raise @moonredis.RedisError,
) -> R raise @moonredis.RedisError {
  let conn = self.acquire()
  let mut broken = false
  errdefer (@async.protect_from_cancel(() => {
    if broken {
      self.discard(conn) catch {
        _ => ()
      }
    } else {
      self.release(conn) catch {
        _ => ()
      }
    }
  }) catch {
    _ => ()
  })
  let result = f(conn) catch {
    @moonredis.Connection(m) => {
      broken = true
      raise @moonredis.Connection(m)
    }
    @moonredis.Closed => {
      broken = true
      raise @moonredis.Closed
    }
    @moonredis.Protocol(m) => {
      broken = true
      raise @moonredis.Protocol(m)
    }
    @moonredis.Reply(m) => raise @moonredis.Reply(m)
    @moonredis.Aborted => raise @moonredis.Aborted
  }
  self.release(conn) catch {
    _ => ()
  }
  result
}

///|
/// Evict expired idle connections according to `idle_timeout`.
pub async fn Pool::evict(self : Pool) -> Int32 {
  self.inner.evict()
}

///|
/// Close the pool and destroy all idle connections.
pub async fn Pool::close(self : Pool) -> Unit {
  self.inner.close()
}

///|
/// How many idle connections the pool holds.
pub fn Pool::idle_count(self : Pool) -> Int32 {
  self.inner.idle()
}

///|
/// Snapshot of live/idle/busy/loan/eviction pool counters.
pub fn Pool::books(self : Pool) -> @moonpool.Books {
  self.inner.books()
}

///|
/// Convert `PoolOptions` into `@moonpool.Limits`.
pub fn Pool::limits(self : Pool) -> @moonpool.Limits {
  pool_limits(self.options.pool)
}
